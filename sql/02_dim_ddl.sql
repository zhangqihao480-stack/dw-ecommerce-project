USE dw_ecommerce;

-- 1. 日期维表（覆盖 2026-11-01 至 2026-12-31，共 61 天）
DROP TABLE IF EXISTS dim_date;
CREATE TABLE dim_date (
    dt             DATE       PRIMARY KEY COMMENT '日期',
    year_num       INT        COMMENT '年',
    month_num      INT        COMMENT '月',
    day_num        INT        COMMENT '日',
    day_of_week    INT        COMMENT '星期几（MySQL标准: 1=周日, 7=周六）',
    is_weekend     TINYINT    COMMENT '是否周末（1是/0否）',
    year_month_str VARCHAR(7) COMMENT '年月（YYYY-MM）'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DIM-公共日期维表';

-- 用 MySQL 8.0 递归 CTE 一键生成连续 61 天日期（面试偶尔会考的实用写法）
INSERT INTO dim_date
WITH RECURSIVE date_seq AS (
    SELECT DATE('2026-11-01') AS dt
    UNION ALL
    SELECT DATE_ADD(dt, INTERVAL 1 DAY)
    FROM date_seq
    WHERE dt < DATE('2026-12-31')
)
SELECT
    dt,
    YEAR(dt)                                           AS year_num,
    MONTH(dt)                                          AS month_num,
    DAY(dt)                                            AS day_num,
    DAYOFWEEK(dt)                                      AS day_of_week,
    CASE WHEN DAYOFWEEK(dt) IN (1, 7) THEN 1 ELSE 0 END AS is_weekend,
    DATE_FORMAT(dt, '%Y-%m')                           AS year_month_str
FROM date_seq;

-- 2. 商品成本拉链表（正式表）
DROP TABLE IF EXISTS dim_sku_cost_zip;
CREATE TABLE dim_sku_cost_zip (
    sku_code      VARCHAR(32)    COMMENT '清洗后的标准商品编码',
    category_l1   VARCHAR(32)    COMMENT '一级类目',
    category_l2   VARCHAR(32)    COMMENT '二级类目',
    purchase_cost DECIMAL(18, 2) COMMENT '采购单价',
    fba_fee       DECIMAL(18, 2) COMMENT 'FBA配送费',
    start_date    DATE           COMMENT '生效开始日期',
    end_date      DATE           COMMENT '生效结束日期（9999-12-31表示当前有效）',
    PRIMARY KEY (sku_code, start_date),
    INDEX idx_end_date (end_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DIM-商品成本与类目拉链表(SCD2)';

-- 3. 商品成本拉链表（临时暂存表，结构与正式表完全一致）
DROP TABLE IF EXISTS dim_sku_cost_zip_tmp;
CREATE TABLE dim_sku_cost_zip_tmp LIKE dim_sku_cost_zip;