USE dw_ecommerce;

-- === 模拟调度传参：请依次改成 '2026-11-01'、'2026-11-15'、'2026-11-25' 各运行一次 ===
SET @do_date = '2026-11-01';

-- 第 1 步：清空临时表，计算当日最新拉链状态
TRUNCATE TABLE dim_sku_cost_zip_tmp;

INSERT INTO dim_sku_cost_zip_tmp (
    sku_code, category_l1, category_l2, purchase_cost, fba_fee, start_date, end_date
)
-- 第一段：处理旧拉链表（原本有效且今天有变更的 -> 闭链为昨天）
SELECT
    o.sku_code,
    o.category_l1,
    o.category_l2,
    o.purchase_cost,
    o.fba_fee,
    o.start_date,
    CASE
        WHEN o.end_date = '9999-12-31' AND n.sku_code IS NOT NULL 
        THEN DATE_SUB(@do_date, INTERVAL 1 DAY)
        WHEN o.end_date = '9999-12-31' AND n.sku_code IS NULL     
        THEN CAST('9999-12-31' AS DATE)
        ELSE o.end_date

    END AS end_date
FROM dim_sku_cost_zip o
LEFT JOIN (
    SELECT DISTINCT
        UPPER(TRIM(sku_code)) AS sku_code
    FROM ods_sku_cost_inc
    WHERE dt = @do_date
) n
  ON o.sku_code = n.sku_code
WHERE o.start_date < @do_date

UNION ALL

-- 第二段：当日所有新增或变更记录，清洗 SKU 后全部开链
SELECT
    UPPER(TRIM(sku_code)) AS sku_code,
    category_l1,
    category_l2,
    purchase_cost,
    fba_fee,
    CAST(@do_date AS DATE)      AS start_date,
    CAST('9999-12-31' AS DATE)  AS end_date
FROM ods_sku_cost_inc
WHERE dt = @do_date;

-- 第 2 步：临时表写入成功后，覆写正式拉链表
TRUNCATE TABLE dim_sku_cost_zip;
INSERT INTO dim_sku_cost_zip
SELECT * FROM dim_sku_cost_zip_tmp;