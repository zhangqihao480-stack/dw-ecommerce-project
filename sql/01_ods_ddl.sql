-- 1. 创建数仓项目专用库
CREATE DATABASE IF NOT EXISTS dw_ecommerce
DEFAULT CHARACTER SET utf8mb4
COLLATE utf8mb4_0900_ai_ci;

USE dw_ecommerce;

-- 表 1：商品成本与类目增量变更表（ODS）
DROP TABLE IF EXISTS ods_sku_cost_inc;
CREATE TABLE ods_sku_cost_inc (
    sku_code      VARCHAR(64)    COMMENT '商品编码（原始值，含脏空格与小写）',
    category_l1   VARCHAR(32)    COMMENT '一级类目',
    category_l2   VARCHAR(32)    COMMENT '二级类目',
    purchase_cost DECIMAL(18, 2) COMMENT '采购单价',
    fba_fee       DECIMAL(18, 2) COMMENT 'FBA配送费',
    dt            DATE           COMMENT '变更生效日期',
    INDEX idx_dt (dt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ODS-商品成本增量变更表';

-- 表 2：ERP 订单明细推送流水表（ODS）
-- 注意：故意不以 (order_id, sku_code) 设唯一键，因为 ODS 必须接纳上游重复推送
DROP TABLE IF EXISTS ods_erp_order_item;
CREATE TABLE ods_erp_order_item (
    log_id        BIGINT         PRIMARY KEY COMMENT '推送流水ID',
    order_id      BIGINT         COMMENT '订单号',
    sku_code      VARCHAR(64)    COMMENT '商品编码（原始值）',
    shop_id       VARCHAR(32)    COMMENT '店铺ID',
    warehouse_id  VARCHAR(32)    COMMENT '发货仓库ID',
    status        VARCHAR(16)    COMMENT '订单状态（pending/paid/refund）',
    is_test       TINYINT        COMMENT '是否测试单（1是/0否）',
    sale_qty      INT            COMMENT '购买件数',
    pay_amount    DECIMAL(18, 2) COMMENT '实付金额',
    refund_amt    DECIMAL(18, 2) COMMENT '退款金额',
    order_time    DATETIME       COMMENT '下单时间',
    update_time   DATETIME       COMMENT '推送更新时间',
    dt            DATE           COMMENT '业务日期',
    INDEX idx_dt (dt),
    INDEX idx_order_sku (order_id, sku_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ODS-ERP订单明细推送流水表';

-- 表 3：站内广告日明细表（ODS）
DROP TABLE IF EXISTS ods_ppc_daily;
CREATE TABLE ods_ppc_daily (
    ad_group_id   VARCHAR(32)    COMMENT '广告组ID',
    sku_code      VARCHAR(64)    COMMENT '商品编码（原始值）',
    shop_id       VARCHAR(32)    COMMENT '店铺ID',
    impressions   INT            COMMENT '曝光量',
    clicks        INT            COMMENT '点击量',
    ad_spend      DECIMAL(18, 2) COMMENT '广告花费',
    dt            DATE           COMMENT '广告日期',
    INDEX idx_dt (dt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ODS-站内广告日明细表';

-- 表 4：FBA 每日仓库库存快照表（ODS）
DROP TABLE IF EXISTS ods_fba_stock_daily;
CREATE TABLE ods_fba_stock_daily (
    warehouse_id  VARCHAR(32)    COMMENT '仓库ID',
    sku_code      VARCHAR(64)    COMMENT '商品编码',
    available_qty INT            COMMENT '可售库存',
    inbound_qty   INT            COMMENT '在途库存',
    dt            DATE           COMMENT '快照日期',
    INDEX idx_dt (dt)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ODS-FBA每日仓库库存快照表';

-- 表 5：头程货件履约节点事件表（ODS）
DROP TABLE IF EXISTS ods_shipment_events;
CREATE TABLE ods_shipment_events (
    shipment_id   VARCHAR(32)    COMMENT '头程货件号',
    sku_code      VARCHAR(64)    COMMENT '商品编码',
    warehouse_id  VARCHAR(32)    COMMENT '目的仓ID',
    qty           INT            COMMENT '发货件数',
    event_type    VARCHAR(32)    COMMENT '节点类型（ready/depart/customs_clear/received）',
    event_time    DATETIME       COMMENT '节点发生时间',
    dt            DATE           COMMENT '事件日期',
    INDEX idx_dt (dt),
    INDEX idx_shipment (shipment_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ODS-头程货件履约节点事件表';