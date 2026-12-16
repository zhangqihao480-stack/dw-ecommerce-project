```mermaid
erDiagram
    dim_date ||--o{ dwd_trd_order_item_di : has
    dim_date ||--o{ dwd_mkt_ppc_di : has
    dim_date ||--o{ dwd_inv_fba_stock_df : has

    dim_sku_cost_zip ||--o{ dwd_trd_order_item_di : prices
    dim_sku_cost_zip ||--o{ dwd_mkt_ppc_di : prices
    dim_sku_cost_zip ||--o{ dwd_inv_fba_stock_df : prices
    dim_sku_cost_zip ||--o{ dwd_log_shipment_lifecycle_df : ships

    dim_date {
        date dt PK
        int year_num
        int month_num
        int is_weekend
    }

    dim_sku_cost_zip {
        varchar sku_code PK
        date start_date PK
        date end_date
        varchar category_l1
        decimal purchase_cost
        decimal fba_fee
    }

    dwd_trd_order_item_di {
        bigint order_id PK
        varchar sku_code PK
        date dt
        int sale_qty
        decimal pay_amount
        decimal total_cogs
    }

    dwd_mkt_ppc_di {
        date dt PK
        varchar ad_group_id PK
        varchar sku_code PK
        int impressions
        int clicks
        decimal ad_spend
    }

    dwd_inv_fba_stock_df {
        date dt PK
        varchar warehouse_id PK
        varchar sku_code PK
        int available_qty
        int inbound_qty
    }

    dwd_log_shipment_lifecycle_df {
        varchar shipment_id PK
        varchar sku_code
        varchar warehouse_id
        datetime ready_time
        datetime received_time
        decimal total_lead_days
    }
```