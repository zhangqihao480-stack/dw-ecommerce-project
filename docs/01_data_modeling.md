```mermaid
erDiagram
    dim_date ||--o{ dwd_trd_order_item_di : "dt = dt"
    dim_date ||--o{ dwd_mkt_ppc_di : "dt = dt"
    dim_date ||--o{ dwd_inv_fba_stock_df : "dt = dt"

    dim_sku_cost_zip ||--o{ dwd_trd_order_item_di : "sku_code + 日期区间匹配"
    dim_sku_cost_zip ||--o{ dwd_mkt_ppc_di : "sku_code + 日期区间匹配"
    dim_sku_cost_zip ||--o{ dwd_inv_fba_stock_df : "sku_code + 日期区间匹配"
    dim_sku_cost_zip ||--o{ dwd_log_shipment_lifecycle_df : "sku_code"

    dim_date {
        date dt PK "日期"
        int year_num "年"
        int month_num "月"
        tinyint is_weekend "是否周末"
    }

    dim_sku_cost_zip {
        varchar sku_code PK "清洗后SKU编码"
        date start_date PK "生效开始日期"
        date end_date "生效结束日期"
        varchar category_l1 "一级类目"
        varchar category_l2 "二级类目"
        decimal purchase_cost "采购单价"
        decimal fba_fee "FBA配送费"
    }

    dwd_trd_order_item_di {
        bigint order_id PK "订单号(退化维度)"
        varchar sku_code PK "SKU编码(FK)"
        date dt "业务日期(FK)"
        varchar shop_id "店铺(退化维度)"
        varchar warehouse_id "仓库(退化维度)"
        int sale_qty "销量(可加)"
        decimal pay_amount "实付金额(可加)"
        decimal total_cogs "固化采购成本(可加)"
        decimal total_fba_fee "固化配送费(可加)"
    }

    dwd_mkt_ppc_di {
        date dt PK "广告日期(FK)"
        varchar ad_group_id PK "广告组"
        varchar sku_code PK "SKU编码(FK)"
        int impressions "曝光量(可加)"
        int clicks "点击量(可加)"
        decimal ad_spend "广告花费(可加)"
    }

    dwd_inv_fba_stock_df {
        date dt PK "快照日期(FK)"
        varchar warehouse_id PK "仓库"
        varchar sku_code PK "SKU编码(FK)"
        int available_qty "可售库存(半可加)"
        int inbound_qty "在途库存(半可加)"
    }

    dwd_log_shipment_lifecycle_df {
        varchar shipment_id PK "货件号"
        varchar sku_code "SKU编码(FK)"
        varchar warehouse_id "目的仓"
        datetime ready_time "备货完成时间"
        datetime depart_time "离港时间"
        datetime customs_clear_time "清关时间"
        datetime received_time "上架时间"
        decimal total_lead_days "总履约天数"
    }
```