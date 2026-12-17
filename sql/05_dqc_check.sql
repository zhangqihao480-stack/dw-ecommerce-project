USE dw_ecommerce;

-- 检查 1：各层表行数基线核对
SELECT 'dim_date' AS check_item, COUNT(*) AS actual_cnt, 61 AS expected_cnt,
       IF(COUNT(*) = 61, 'PASS', 'FAIL') AS status FROM dim_date
UNION ALL
SELECT 'dim_sku_cost_zip (总行)', COUNT(*), 65,
       IF(COUNT(*) = 65, 'PASS', 'FAIL') FROM dim_sku_cost_zip
UNION ALL
SELECT 'dim_sku_cost_zip (当前有效)', COUNT(*), 50,
       IF(COUNT(*) = 50, 'PASS', 'FAIL') FROM dim_sku_cost_zip
WHERE end_date = '9999-12-31'
UNION ALL
SELECT 'dws_sku_biz_1d', COUNT(*), 1750,
       IF(COUNT(*) = 1750, 'PASS', 'FAIL') FROM dws_sku_biz_1d
UNION ALL
SELECT 'ads_sku_profit_replenish_1d', COUNT(*), 1750,
       IF(COUNT(*) = 1750, 'PASS', 'FAIL') FROM ads_sku_profit_replenish_1d
UNION ALL
SELECT 'ads_log_shipment_sla', COUNT(*), 2,
       IF(COUNT(*) = 2, 'PASS', 'FAIL') FROM ads_log_shipment_sla;


       -- 检查 2：拉链表连续性检查（无重叠、无断层、起止合法、末条指向 9999-12-31）
WITH zip_seq AS (
    SELECT
        sku_code,
        start_date,
        end_date,
        LEAD(start_date) OVER (PARTITION BY sku_code ORDER BY start_date) AS next_start_date
    FROM dim_sku_cost_zip
)
SELECT
    '拉链表时间重叠/断层数' AS check_item,
    COALESCE(SUM(CASE WHEN next_start_date IS NOT NULL AND DATEDIFF(next_start_date, end_date) <> 1 THEN 1 ELSE 0 END), 0) AS bad_cnt,
    IF(COALESCE(SUM(CASE WHEN next_start_date IS NOT NULL AND DATEDIFF(next_start_date, end_date) <> 1 THEN 1 ELSE 0 END), 0) = 0, 'PASS', 'FAIL') AS status
FROM zip_seq
UNION ALL
SELECT
    '拉链表起止倒挂(end<start)',
    COALESCE(SUM(CASE WHEN end_date < start_date THEN 1 ELSE 0 END), 0),
    IF(COALESCE(SUM(CASE WHEN end_date < start_date THEN 1 ELSE 0 END), 0) = 0, 'PASS', 'FAIL')
FROM zip_seq
UNION ALL
SELECT
    '拉链表末条未指向9999-12-31',
    COALESCE(SUM(CASE WHEN next_start_date IS NULL AND end_date <> '9999-12-31' THEN 1 ELSE 0 END), 0),
    IF(COALESCE(SUM(CASE WHEN next_start_date IS NULL AND end_date <> '9999-12-31' THEN 1 ELSE 0 END), 0) = 0, 'PASS', 'FAIL')
FROM zip_seq;


-- 检查 3：端到端数据守恒对账（ODS清洗后 = DWD = DWS = ADS）
WITH ods_order_clean AS (
    SELECT
        SUM(sale_qty)   AS qty,
        SUM(pay_amount) AS amt,
        SUM(refund_amt) AS ref_amt
    FROM (
        SELECT
            sale_qty, pay_amount, refund_amt,
            ROW_NUMBER() OVER (
                PARTITION BY order_id, UPPER(TRIM(sku_code))
                ORDER BY update_time DESC, log_id DESC
            ) AS rn
        FROM ods_erp_order_item
        WHERE COALESCE(is_test, 0) = 0
    ) t
    WHERE rn = 1
),
dwd_order AS (
    SELECT SUM(sale_qty) AS qty, SUM(pay_amount) AS amt, SUM(refund_amt) AS ref_amt
    FROM dwd_trd_order_item_di
),
dws_agg AS (
    SELECT
        SUM(sale_qty) AS qty, SUM(pay_amount) AS amt, SUM(refund_amt) AS ref_amt,
        SUM(ad_spend) AS ad_spend, SUM(impressions) AS imp, SUM(clicks) AS clk,
        SUM(available_qty) AS avail, SUM(inbound_qty) AS inb
    FROM dws_sku_biz_1d
),
ads_agg AS (
    SELECT SUM(sale_qty) AS qty, SUM(pay_amount) AS amt, SUM(ad_spend) AS ad_spend
    FROM ads_sku_profit_replenish_1d
),
ods_ppc AS (
    SELECT SUM(impressions) AS imp, SUM(clicks) AS clk, SUM(ad_spend) AS ad_spend
    FROM ods_ppc_daily
),
ods_stock AS (
    SELECT SUM(available_qty) AS avail, SUM(inbound_qty) AS inb
    FROM ods_fba_stock_daily
),
ods_ship AS (
    SELECT COUNT(DISTINCT shipment_id) AS ship_cnt FROM ods_shipment_events
),
ads_ship AS (
    SELECT SUM(total_shipments) AS ship_cnt, SUM(received_cnt + in_transit_cnt) AS split_sum
    FROM ads_log_shipment_sla
)
SELECT '订单销量: ODS->DWD' AS check_item, o.qty AS left_val, d.qty AS right_val, o.qty - d.qty AS diff, IF(o.qty = d.qty, 'PASS', 'FAIL') AS status FROM ods_order_clean o CROSS JOIN dwd_order d
UNION ALL
SELECT '订单实付: ODS->DWD', o.amt, d.amt, o.amt - d.amt, IF(o.amt = d.amt, 'PASS', 'FAIL') FROM ods_order_clean o CROSS JOIN dwd_order d
UNION ALL
SELECT '订单退款: ODS->DWD', o.ref_amt, d.ref_amt, o.ref_amt - d.ref_amt, IF(o.ref_amt = d.ref_amt, 'PASS', 'FAIL') FROM ods_order_clean o CROSS JOIN dwd_order d
UNION ALL
SELECT '订单销量: DWD->DWS', d.qty, w.qty, d.qty - w.qty, IF(d.qty = w.qty, 'PASS', 'FAIL') FROM dwd_order d CROSS JOIN dws_agg w
UNION ALL
SELECT '订单实付: DWD->DWS', d.amt, w.amt, d.amt - w.amt, IF(d.amt = w.amt, 'PASS', 'FAIL') FROM dwd_order d CROSS JOIN dws_agg w
UNION ALL
SELECT '订单实付: DWS->ADS', w.amt, a.amt, w.amt - a.amt, IF(w.amt = a.amt, 'PASS', 'FAIL') FROM dws_agg w CROSS JOIN ads_agg a
UNION ALL
SELECT '广告曝光: ODS->DWS', p.imp, w.imp, p.imp - w.imp, IF(p.imp = w.imp, 'PASS', 'FAIL') FROM ods_ppc p CROSS JOIN dws_agg w
UNION ALL
SELECT '广告点击: ODS->DWS', p.clk, w.clk, p.clk - w.clk, IF(p.clk = w.clk, 'PASS', 'FAIL') FROM ods_ppc p CROSS JOIN dws_agg w
UNION ALL
SELECT '广告花费: ODS->DWS', p.ad_spend, w.ad_spend, p.ad_spend - w.ad_spend, IF(p.ad_spend = w.ad_spend, 'PASS', 'FAIL') FROM ods_ppc p CROSS JOIN dws_agg w
UNION ALL
SELECT '广告花费: DWS->ADS', w.ad_spend, a.ad_spend, w.ad_spend - a.ad_spend, IF(w.ad_spend = a.ad_spend, 'PASS', 'FAIL') FROM dws_agg w CROSS JOIN ads_agg a
UNION ALL
SELECT '可售库存总和: ODS->DWS', s.avail, w.avail, s.avail - w.avail, IF(s.avail = w.avail, 'PASS', 'FAIL') FROM ods_stock s CROSS JOIN dws_agg w
UNION ALL
SELECT '在途库存总和: ODS->DWS', s.inb, w.inb, s.inb - w.inb, IF(s.inb = w.inb, 'PASS', 'FAIL') FROM ods_stock s CROSS JOIN dws_agg w
UNION ALL
SELECT '头程货件数: ODS->ADS', os.ship_cnt, as_.ship_cnt, os.ship_cnt - as_.ship_cnt, IF(os.ship_cnt = as_.ship_cnt, 'PASS', 'FAIL') FROM ods_ship os CROSS JOIN ads_ship as_
UNION ALL
SELECT '头程阶段拆分闭合', as_.ship_cnt, as_.split_sum, as_.ship_cnt - as_.split_sum, IF(as_.ship_cnt = as_.split_sum, 'PASS', 'FAIL') FROM ads_ship as_;


-- 检查 4：脏 SKU 残留与维表未命中检查（COLLATE utf8mb4_bin 强制区分大小写）
SELECT 'dim_sku_cost_zip 脏SKU' AS check_item, COUNT(*) AS bad_cnt,
       IF(COUNT(*) = 0, 'PASS', 'FAIL') AS status
FROM dim_sku_cost_zip
WHERE sku_code COLLATE utf8mb4_bin <> UPPER(TRIM(sku_code)) COLLATE utf8mb4_bin
UNION ALL
SELECT 'dwd_trd_order_item_di 脏SKU', COUNT(*), IF(COUNT(*) = 0, 'PASS', 'FAIL')
FROM dwd_trd_order_item_di
WHERE sku_code COLLATE utf8mb4_bin <> UPPER(TRIM(sku_code)) COLLATE utf8mb4_bin
UNION ALL
SELECT 'dwd_mkt_ppc_di 脏SKU', COUNT(*), IF(COUNT(*) = 0, 'PASS', 'FAIL')
FROM dwd_mkt_ppc_di
WHERE sku_code COLLATE utf8mb4_bin <> UPPER(TRIM(sku_code)) COLLATE utf8mb4_bin
UNION ALL
SELECT 'dws_sku_biz_1d 脏SKU', COUNT(*), IF(COUNT(*) = 0, 'PASS', 'FAIL')
FROM dws_sku_biz_1d
WHERE sku_code COLLATE utf8mb4_bin <> UPPER(TRIM(sku_code)) COLLATE utf8mb4_bin
UNION ALL
SELECT 'dws_sku_biz_1d 未知类目', COUNT(*), IF(COUNT(*) = 0, 'PASS', 'FAIL')
FROM dws_sku_biz_1d
WHERE category_l1 = '未知';


-- 检查 5a：SKU-001 在 11-15（+3.00/+0.50）与 11-25（-1.50）前后的历史固化单价
SELECT
    dt,
    SUM(sale_qty)                                AS qty,
    ROUND(SUM(total_cogs) / SUM(sale_qty), 2)    AS unit_purchase_cost,
    ROUND(SUM(total_fba_fee) / SUM(sale_qty), 2) AS unit_fba_fee
FROM dwd_trd_order_item_di
WHERE sku_code = 'SKU-001'
  AND dt IN ('2026-11-14', '2026-11-15', '2026-11-24', '2026-11-25')
GROUP BY dt
ORDER BY dt;

-- 检查 5b：查看 3 个埋点样本在 ADS 层的当前结果
SELECT dt, sku_code, sale_qty, pay_amount, sales_7d, sales_30d, available_qty, inbound_qty, dos_7d, replenish_alert
FROM ads_sku_profit_replenish_1d
WHERE (sku_code = 'SKU-001' AND dt >= '2026-12-03')
   OR (sku_code = 'SKU-003' AND dt BETWEEN '2026-11-30' AND '2026-12-02')
   OR (sku_code = 'SKU-004' AND dt = '2026-12-05')
ORDER BY sku_code, dt;

-- 检查 5c：查看头程物流各仓 SLA
SELECT * FROM ads_log_shipment_sla ORDER BY warehouse_id;