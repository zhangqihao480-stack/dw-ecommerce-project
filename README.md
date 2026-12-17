# 跨境电商离线数仓实战项目（dw-ecommerce-project）

基于 **MySQL 8.0 + Python** 搭建的跨境电商（亚马逊美国站模式）5 层离线数据仓库实战项目，模拟交易、站内广告、FBA 库存、头程物流四大业务域从脏数据入库、分层建模到指标加工与自动化质量稽核的完整链路。

## 业务与数据规模

- **时间范围**：35 天业务流水（`2026-11-01` 至 `2026-12-05`），日期维表覆盖至 `2026-12-31`（共 61 天）
- **商品与范围**：50 个 SKU、6 个二级类目、2 个店铺（`SHOP-US-01` / `SHOP-US-02`）、2 个目的仓（`WH-US-W` / `WH-US-E`）
- **仿真脏数据与业务埋点**：
  - SKU 编码含前后空格与小写脏字符，订单表含约 4% 重复推送（先 `pending` 后终态）、约 2% 测试单、约 8% 退款单
  - 商品采购价与 FBA 配送费在 `2026-11-15` 和 `2026-11-25` 分阶段调价
  - 模拟爆款低库存（`SKU-001`）、断销 3 天（`SKU-003`）、近 7 天零动销高库存滞销（`SKU-004`）

## 项目目录结构

```text
dw-ecommerce-project/
├── data/raw/                   # 仿真原始 CSV（已加入 .gitignore）
├── docs/
│   └── 01_data_modeling.md     # ER 建模文档（Mermaid）
├── scripts/
│   ├── db_config.example.py    # MySQL 连接配置模板
│   ├── db_config.py            # 本地连接配置（已加入 .gitignore）
│   ├── 01_gen_raw_data.py      # 生成 5 份原始业务 CSV
│   ├── 02_load_ods.py          # 幂等批量导入 ODS 层
│   └── 03_run_pipeline.py      # 一键调度脚本（ODS -> DIM -> DWD -> DWS/ADS -> DQC）
└── sql/
    ├── 01_ods_ddl.sql          # ODS 贴源层建表
    ├── 02_dim_ddl.sql          # DIM 日期维表与成本拉链表建表
    ├── 02_dim_sku_zip_etl.sql  # 商品成本拉链表（SCD2）加工模板
    ├── 03_dwd_ddl.sql          # DWD 四张事实表建表
    ├── 03_dwd_etl.sql          # DWD 清洗、去重、成本固化与行转列
    ├── 04_dws_ads_ddl.sql      # DWS 宽表与 ADS 应用表建表
    ├── 04_dws_ads_etl.sql      # 骨架补零、滚动窗口、DOS 与 SLA 汇总
    └── 05_dqc_check.sql        # 全链路数据质量稽核脚本（28 项自动断言）
```

## 数仓分层设计

| 层级 | 核心表 | 表类型 / 说明 |
| :--- | :--- | :--- |
| **ODS** | `ods_sku_cost_inc`、`ods_erp_order_item`、`ods_ppc_daily`、`ods_fba_stock_daily`、`ods_shipment_events` | 原样承接上游数据，订单表不设 `(order_id, sku_code)` 唯一键以容纳重复推送 |
| **DIM** | `dim_date`、`dim_sku_cost_zip` | 递归 CTE 生成连续日期维表；临时表覆写构建商品成本拉链表（SCD2） |
| **DWD** | `dwd_trd_order_item_di`、`dwd_mkt_ppc_di` | 事务事实表：过滤测试单、按更新时间去重、按业务日期匹配拉链表固化历史成本 |
| **DWD** | `dwd_inv_fba_stock_df` | 周期快照事实表：每日仓 × SKU 可售与在途库存（半可加事实） |
| **DWD** | `dwd_log_shipment_lifecycle_df` | 累积快照事实表：头程节点事件行转列，计算海运在途与全链路履约天数 |
| **DWS** | `dws_sku_biz_1d` | 35 天 × 50 SKU = 1750 行连续骨架补零，三类事实预聚合至 `(dt, sku_code)` 后关联防膨胀 |
| **ADS** | `ads_sku_profit_replenish_1d`、`ads_log_shipment_sla` | 单品毛利/毛利率/TACoS、近 7/30 天滚动销量与补货预警标签；各目的仓头程 SLA |

## 核心数仓实践

- **SCD2 拉链表与历史成本固化**：商品成本与 FBA 费变更时通过临时暂存表完成闭链/开链，订单按 `order.dt BETWEEN start_date AND end_date` 精确锁定下单当天的单价，避免后期调价篡改历史毛利。
- **Kimball 三类事实表落地**：在同一套业务中同时实现事务事实表、周期快照事实表与累积快照事实表。
- **防发散膨胀与防断层**：DWS 层先将订单、广告、库存分别预聚合到 `(dt, sku_code)` 粒度再关联；先通过 `dim_date × SKU` 构造连续骨架并补零，防止断销日导致 `ROWS BETWEEN` 滑动窗口偏移。
- **动态调度与 DQC 熔断门禁**：`03_run_pipeline.py` 自动从 ODS 读取成本变更日循环驱动拉链表，全链路结束后执行 `05_dqc_check.sql`，共 28 项自动断言（行数基线、拉链表连续性、上下游金额/件数守恒、大小写敏感脏字符与维表未命中检测），任一项出现 `FAIL` 立即抛异常退出。

## 快速运行指南

### 1. 环境准备

- MySQL 8.0+（需支持递归 CTE 与窗口函数）
- Python 3.8+，安装依赖：

```bash
pip install pymysql
```

### 2. 配置数据库连接

复制 `scripts/db_config.example.py` 为 `scripts/db_config.py`，填入本地 MySQL 密码（`db_config.py` 已忽略，不会被提交到 Git）。

### 3. 初始化表结构（首次执行）

在 MySQL 客户端中按顺序执行以下 DDL：

1. `sql/01_ods_ddl.sql`
2. `sql/02_dim_ddl.sql`
3. `sql/03_dwd_ddl.sql`
4. `sql/04_dws_ads_ddl.sql`

### 4. 生成原始数据并一键调度

```bash
# 如 data/raw/ 下暂无 CSV，先执行造数脚本
python scripts/01_gen_raw_data.py

# 一键执行 ODS -> DIM -> DWD -> DWS/ADS -> DQC 全链路
python scripts/03_run_pipeline.py
```

预期结尾输出 `DQC 稽核完成：通过 28 项，失败 0 项` 即代表全链路运行与校验通过（支持幂等重跑）。