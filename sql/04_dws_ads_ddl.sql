USE dw_ecommerce;

-- 1. DWS 层：SKU 日粒度经营汇总宽表
DROP TABLE IF EXISTS dws_sku_biz_1d;
CREATE TABLE dws_sku_biz_1d (
    dt             DATE           COMMENT '业务日期',
    sku_code       VARCHAR(32)    COMMENT '标准SKU编码',
    category_l1    VARCHAR(32)    COMMENT '一级类目',
    category_l2    VARCHAR(32)    COMMENT '二级类目',
    sale_qty       INT            COMMENT '当日总销量',
    pay_amount     DECIMAL(18, 2) COMMENT '当日实付GMV',
    refund_amt     DECIMAL(18, 2) COMMENT '当日退款金额',
    total_cogs     DECIMAL(18, 2) COMMENT '当日采购总成本',
    total_fba_fee  DECIMAL(18, 2) COMMENT '当日FBA总配送费',
    impressions    INT            COMMENT '当日广告曝光量',
    clicks         INT            COMMENT '当日广告点击量',
    ad_spend       DECIMAL(18, 2) COMMENT '当日广告花费',
    available_qty  INT            COMMENT '当日全仓可售库存',
    inbound_qty    INT            COMMENT '当日全仓在途库存',
    PRIMARY KEY (dt, sku_code),
    INDEX idx_sku_dt (sku_code, dt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='DWS-SKU日粒度经营汇总宽表';

-- 2. ADS 层：单品毛利与补货预警监控表
DROP TABLE IF EXISTS ads_sku_profit_replenish_1d;
CREATE TABLE ads_sku_profit_replenish_1d (
    dt                DATE           COMMENT '统计日期',
    sku_code          VARCHAR(32)    COMMENT '标准SKU编码',
    category_l1       VARCHAR(32)    COMMENT '一级类目',
    sale_qty          INT            COMMENT '当日销量',
    pay_amount        DECIMAL(18, 2) COMMENT '当日GMV',
    ad_spend          DECIMAL(18, 2) COMMENT '当日广告费',
    gross_profit      DECIMAL(18, 2) COMMENT '当日毛利(实付-退款-采购-FBA-广告)',
    gross_margin      DECIMAL(8, 4)  COMMENT '当日毛利率',
    tacos             DECIMAL(8, 4)  COMMENT '当日广告占比(TACoS)',
    sales_7d          INT            COMMENT '近7天滚动总销量',
    sales_30d         INT            COMMENT '近30天滚动总销量',
    available_qty     INT            COMMENT '当日可售库存',
    inbound_qty       INT            COMMENT '当日在途库存',
    dos_7d            DECIMAL(10, 1) COMMENT '按近7天日均计算的库存可售天数(DOS)',
    replenish_alert   VARCHAR(32)    COMMENT '补货与滞销预警标签',
    PRIMARY KEY (dt, sku_code),
    INDEX idx_dt_alert (dt, replenish_alert)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ADS-单品毛利与补货预警表';

-- 3. ADS 层：头程物流各仓履约时效 SLA 汇总表
DROP TABLE IF EXISTS ads_log_shipment_sla;
CREATE TABLE ads_log_shipment_sla (
    warehouse_id      VARCHAR(32)   PRIMARY KEY COMMENT '目的仓ID',
    total_shipments   INT           COMMENT '总发货批次数',
    received_cnt      INT           COMMENT '已上架批次数',
    in_transit_cnt    INT           COMMENT '在途/清关中批次数',
    avg_transit_days  DECIMAL(8, 2) COMMENT '平均海运在途天数',
    avg_lead_days     DECIMAL(8, 2) COMMENT '平均全链路履约天数'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ADS-头程物流履约时效SLA表';