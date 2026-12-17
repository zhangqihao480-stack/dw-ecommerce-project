USE dw_ecommerce;

-- =========================================================================
-- 任务 1：加工 DWS 宽表（日期骨架补零 + 三大业务事实同粒度对齐）
-- =========================================================================
TRUNCATE TABLE dws_sku_biz_1d;

INSERT INTO dws_sku_biz_1d (
    dt, sku_code, category_l1, category_l2,
    sale_qty, pay_amount, refund_amt, total_cogs, total_fba_fee,
    impressions, clicks, ad_spend, available_qty, inbound_qty
)
WITH sku_date_grid AS (
    -- 构造 35 天 × 50 SKU = 1750 行连续无断层骨架
    SELECT
        d.dt,
        s.sku_code
    FROM dim_date d
    CROSS JOIN (SELECT DISTINCT sku_code FROM dim_sku_cost_zip) s
    WHERE d.dt BETWEEN '2026-11-01' AND '2026-12-05'
),
order_agg AS (
    SELECT
        dt,
        sku_code,
        SUM(sale_qty)      AS sale_qty,
        SUM(pay_amount)    AS pay_amount,
        SUM(refund_amt)    AS refund_amt,
        SUM(total_cogs)    AS total_cogs,
        SUM(total_fba_fee) AS total_fba_fee
    FROM dwd_trd_order_item_di
    GROUP BY dt, sku_code
),
ppc_agg AS (
    SELECT
        dt,
        sku_code,
        SUM(impressions) AS impressions,
        SUM(clicks)      AS clicks,
        SUM(ad_spend)    AS ad_spend
    FROM dwd_mkt_ppc_di
    GROUP BY dt, sku_code
),
stock_agg AS (
    SELECT
        dt,
        sku_code,
        SUM(available_qty) AS available_qty,
        SUM(inbound_qty)   AS inbound_qty
    FROM dwd_inv_fba_stock_df
    GROUP BY dt, sku_code
)
SELECT
    g.dt,
    g.sku_code,
    COALESCE(c.category_l1, '未知') AS category_l1,
    COALESCE(c.category_l2, '未知') AS category_l2,
    COALESCE(o.sale_qty, 0)         AS sale_qty,
    COALESCE(o.pay_amount, 0.00)    AS pay_amount,
    COALESCE(o.refund_amt, 0.00)    AS refund_amt,
    COALESCE(o.total_cogs, 0.00)    AS total_cogs,
    COALESCE(o.total_fba_fee, 0.00) AS total_fba_fee,
    COALESCE(p.impressions, 0)      AS impressions,
    COALESCE(p.clicks, 0)           AS clicks,
    COALESCE(p.ad_spend, 0.00)      AS ad_spend,
    COALESCE(k.available_qty, 0)    AS available_qty,
    COALESCE(k.inbound_qty, 0)      AS inbound_qty
FROM sku_date_grid g
LEFT JOIN dim_sku_cost_zip c
  ON g.sku_code = c.sku_code
 AND g.dt >= c.start_date
 AND g.dt <= c.end_date
LEFT JOIN order_agg o ON g.dt = o.dt AND g.sku_code = o.sku_code
LEFT JOIN ppc_agg   p ON g.dt = p.dt AND g.sku_code = p.sku_code
LEFT JOIN stock_agg k ON g.dt = k.dt AND g.sku_code = k.sku_code;

-- =========================================================================
-- 任务 2：加工 ADS 单品毛利与补货预警表（滑动窗口 + DOS + 红黄绿灯）
-- =========================================================================
TRUNCATE TABLE ads_sku_profit_replenish_1d;

INSERT INTO ads_sku_profit_replenish_1d (
    dt, sku_code, category_l1, sale_qty, pay_amount, ad_spend,
    gross_profit, gross_margin, tacos,
    sales_7d, sales_30d, available_qty, inbound_qty, dos_7d, replenish_alert
)
WITH rolling_calc AS (
    SELECT
        dt,
        sku_code,
        category_l1,
        sale_qty,
        pay_amount,
        ad_spend,
        (pay_amount - refund_amt - total_cogs - total_fba_fee - ad_spend) AS gross_profit,
        SUM(sale_qty) OVER (
            PARTITION BY sku_code
            ORDER BY dt
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS sales_7d,
        SUM(sale_qty) OVER (
            PARTITION BY sku_code
            ORDER BY dt
            ROWS BETWEEN 29 PRECEDING AND CURRENT ROW
        ) AS sales_30d,
        available_qty,
        inbound_qty
    FROM dws_sku_biz_1d
),
dos_calc AS (
    SELECT
        *,
        CASE
            WHEN sales_7d > 0 THEN ROUND(available_qty / (sales_7d / 7.0), 1)
            ELSE 999.0
        END AS dos_7d
    FROM rolling_calc
)
SELECT
    dt,
    sku_code,
    category_l1,
    sale_qty,
    pay_amount,
    ad_spend,
    ROUND(gross_profit, 2) AS gross_profit,
    CASE WHEN pay_amount > 0 THEN ROUND(gross_profit / pay_amount, 4) ELSE 0.0000 END AS gross_margin,
    CASE WHEN pay_amount > 0 THEN ROUND(ad_spend / pay_amount, 4)     ELSE 0.0000 END AS tacos,
    sales_7d,
    sales_30d,
    available_qty,
    inbound_qty,
    dos_7d,
    CASE
        WHEN sales_30d = 0 AND available_qty > 0 THEN '滞销预警'
        WHEN available_qty = 0                   THEN '已断货(红灯)'
        WHEN dos_7d < 15                         THEN '急需补货(红灯)'
        WHEN dos_7d < 30                         THEN '建议备货(黄灯)'
        ELSE '库存健康(绿灯)'
    END AS replenish_alert
FROM dos_calc;

-- =========================================================================
-- 任务 3：加工 ADS 头程物流各仓 SLA 汇总表
-- =========================================================================
TRUNCATE TABLE ads_log_shipment_sla;

INSERT INTO ads_log_shipment_sla (
    warehouse_id, total_shipments, received_cnt, in_transit_cnt,
    avg_transit_days, avg_lead_days
)
SELECT
    warehouse_id,
    COUNT(*)                                                                AS total_shipments,
    SUM(CASE WHEN current_stage = '已上架' THEN 1 ELSE 0 END)                AS received_cnt,
    SUM(CASE WHEN current_stage != '已上架' THEN 1 ELSE 0 END)               AS in_transit_cnt,
    ROUND(AVG(transit_days), 2)                                             AS avg_transit_days,
    ROUND(AVG(total_lead_days), 2)                                          AS avg_lead_days
FROM dwd_log_shipment_lifecycle_df
GROUP BY warehouse_id;