USE dw_ecommerce;

-- =========================================================================
-- 任务 1：加工 dwd_trd_order_item_di（去重 + 滤测试单 + 洗SKU + 固化历史成本）
-- =========================================================================
TRUNCATE TABLE dwd_trd_order_item_di;

INSERT INTO dwd_trd_order_item_di (
    order_id, sku_code, shop_id, warehouse_id, category_l1,
    status, sale_qty, pay_amount, refund_amt, total_cogs, total_fba_fee,
    order_time, dt
)
WITH dedup_order AS (
    SELECT
        order_id,
        UPPER(TRIM(sku_code)) AS sku_code,
        shop_id,
        warehouse_id,
        status,
        sale_qty,
        pay_amount,
        refund_amt,
        order_time,
        dt,
        -- 同一订单+同一SKU可能重复推送，按更新时间倒序只保留最新一条
        ROW_NUMBER() OVER (
            PARTITION BY order_id, UPPER(TRIM(sku_code))
            ORDER BY update_time DESC, log_id DESC
        ) AS rn
    FROM ods_erp_order_item
    WHERE COALESCE(is_test, 0) = 0
)
SELECT
    o.order_id,
    o.sku_code,
    o.shop_id,
    o.warehouse_id,
    COALESCE(c.category_l1, '未知')                        AS category_l1,
    o.status,
    o.sale_qty,
    o.pay_amount,
    o.refund_amt,
    ROUND(o.sale_qty * COALESCE(c.purchase_cost, 0.00), 2) AS total_cogs,
    ROUND(o.sale_qty * COALESCE(c.fba_fee, 0.00), 2)       AS total_fba_fee,
    o.order_time,
    o.dt
FROM dedup_order o
-- 核心：按订单业务日期精确匹配拉链表当天的有效价格区间
LEFT JOIN dim_sku_cost_zip c
  ON o.sku_code = c.sku_code
 AND o.dt >= c.start_date
 AND o.dt <= c.end_date
WHERE o.rn = 1;

-- =========================================================================
-- 任务 2：加工 dwd_mkt_ppc_di（清洗广告表脏 SKU）
-- =========================================================================
TRUNCATE TABLE dwd_mkt_ppc_di;

INSERT INTO dwd_mkt_ppc_di (
    dt, ad_group_id, sku_code, shop_id, impressions, clicks, ad_spend
)
SELECT
    dt,
    ad_group_id,
    UPPER(TRIM(sku_code)) AS sku_code,
    shop_id,
    impressions,
    clicks,
    ad_spend
FROM ods_ppc_daily;

-- =========================================================================
-- 任务 3：加工 dwd_inv_fba_stock_df（FBA 每日库存周期快照）
-- =========================================================================
TRUNCATE TABLE dwd_inv_fba_stock_df;

INSERT INTO dwd_inv_fba_stock_df (
    dt, warehouse_id, sku_code, available_qty, inbound_qty
)
SELECT
    dt,
    warehouse_id,
    UPPER(TRIM(sku_code)) AS sku_code,
    available_qty,
    inbound_qty
FROM ods_fba_stock_daily;

-- =========================================================================
-- 任务 4：加工 dwd_log_shipment_lifecycle_df（行转列构建累积快照事实表）
-- =========================================================================
TRUNCATE TABLE dwd_log_shipment_lifecycle_df;

INSERT INTO dwd_log_shipment_lifecycle_df (
    shipment_id, sku_code, warehouse_id, qty,
    ready_time, depart_time, customs_clear_time, received_time,
    transit_days, total_lead_days, current_stage
)
WITH pivoted AS (
    SELECT
        shipment_id,
        MAX(UPPER(TRIM(sku_code))) AS sku_code,
        MAX(warehouse_id)          AS warehouse_id,
        MAX(qty)                   AS qty,
        MAX(CASE WHEN event_type = 'ready'         THEN event_time END) AS ready_time,
        MAX(CASE WHEN event_type = 'depart'        THEN event_time END) AS depart_time,
        MAX(CASE WHEN event_type = 'customs_clear' THEN event_time END) AS customs_clear_time,
        MAX(CASE WHEN event_type = 'received'      THEN event_time END) AS received_time
    FROM ods_shipment_events
    GROUP BY shipment_id
)
SELECT
    shipment_id,
    sku_code,
    warehouse_id,
    qty,
    ready_time,
    depart_time,
    customs_clear_time,
    received_time,
    DATEDIFF(customs_clear_time, depart_time) AS transit_days,
    DATEDIFF(received_time, ready_time)       AS total_lead_days,
    CASE
        WHEN received_time      IS NOT NULL THEN '已上架'
        WHEN customs_clear_time IS NOT NULL THEN '已清关待派送'
        WHEN depart_time        IS NOT NULL THEN '海运在途'
        ELSE '备货待发'
    END AS current_stage
FROM pivoted;