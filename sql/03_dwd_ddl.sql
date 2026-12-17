USE dw_ecommerce;

-- 1. 订单明细事实表（事务事实表）
DROP TABLE IF EXISTS dwd_trd_order_item_di;
CREATE TABLE dwd_trd_order_item_di (
    order_id       BIGINT         COMMENT '订单号（退化维度）',
    sku_code       VARCHAR(32)    COMMENT '清洗后的标准SKU编码',
    shop_id        VARCHAR(32)    COMMENT '店铺ID（退化维度）',
    warehouse_id   VARCHAR(32)    COMMENT '发货仓库ID（退化维度）',
    category_l1    VARCHAR(32)    COMMENT '一级类目（维度退化）',
    status         VARCHAR(16)    COMMENT '订单最终状态（paid/refund）',
    sale_qty       INT            COMMENT '购买件数（可加）',
    pay_amount     DECIMAL(18, 2) COMMENT '实付金额（可加）',
    refund_amt     DECIMAL(18, 2) COMMENT '退款金额（可加）',
    total_cogs     DECIMAL(18, 2) COMMENT '固化采购总成本（可加）',
    total_fba_fee  DECIMAL(18, 2) COMMENT '固化FBA总配送费（可加）',
    order_time     DATETIME       COMMENT '下单时间',
    dt             DATE           COMMENT '业务日期',
    PRIMARY KEY (order_id, sku_code),
    INDEX idx_dt_sku (dt, sku_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DWD-订单明细事务事实表';

-- 2. 站内广告投放事实表（事务事实表）
DROP TABLE IF EXISTS dwd_mkt_ppc_di;
CREATE TABLE dwd_mkt_ppc_di (
    dt             DATE           COMMENT '广告日期',
    ad_group_id    VARCHAR(32)    COMMENT '广告组ID',
    sku_code       VARCHAR(32)    COMMENT '清洗后的标准SKU编码',
    shop_id        VARCHAR(32)    COMMENT '店铺ID',
    impressions    INT            COMMENT '曝光量（可加）',
    clicks         INT            COMMENT '点击量（可加）',
    ad_spend       DECIMAL(18, 2) COMMENT '广告花费（可加）',
    PRIMARY KEY (dt, ad_group_id, sku_code),
    INDEX idx_sku (sku_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DWD-站内广告事务事实表';

-- 3. FBA 每日仓库库存事实表（周期快照事实表）
DROP TABLE IF EXISTS dwd_inv_fba_stock_df;
CREATE TABLE dwd_inv_fba_stock_df (
    dt             DATE           COMMENT '快照日期',
    warehouse_id   VARCHAR(32)    COMMENT '仓库ID',
    sku_code       VARCHAR(32)    COMMENT '清洗后的标准SKU编码',
    available_qty  INT            COMMENT '可售库存（半可加）',
    inbound_qty    INT            COMMENT '在途库存（半可加）',
    PRIMARY KEY (dt, warehouse_id, sku_code),
    INDEX idx_sku (sku_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DWD-FBA库存周期快照事实表';

-- 4. 头程货件履约生命周期事实表（累积快照事实表）
DROP TABLE IF EXISTS dwd_log_shipment_lifecycle_df;
CREATE TABLE dwd_log_shipment_lifecycle_df (
    shipment_id        VARCHAR(32) PRIMARY KEY COMMENT '头程货件号',
    sku_code           VARCHAR(32) COMMENT '清洗后的标准SKU编码',
    warehouse_id       VARCHAR(32) COMMENT '目的仓ID',
    qty                INT         COMMENT '发货件数',
    ready_time         DATETIME    COMMENT '备货完成时间',
    depart_time        DATETIME    COMMENT '离港起运时间',
    customs_clear_time DATETIME    COMMENT '清关完成时间',
    received_time      DATETIME    COMMENT 'FBA上架签收时间',
    transit_days       INT         COMMENT '海运在途天数（清关-离港）',
    total_lead_days    INT         COMMENT '全链路总履约天数（上架-备货）',
    current_stage      VARCHAR(32) COMMENT '当前履约阶段'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DWD-头程货件累积快照事实表';