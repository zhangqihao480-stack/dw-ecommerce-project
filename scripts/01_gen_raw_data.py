import csv
import os
import random
from datetime import date, datetime, timedelta

random.seed(42)

# 输出路径：默认写入项目根目录下的 data/raw
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(BASE_DIR, "data", "raw")
os.makedirs(OUT_DIR, exist_ok=True)

START_DATE = date(2026, 11, 1)
NUM_DAYS = 35
END_DATE = START_DATE + timedelta(days=NUM_DAYS - 1)  # 2026-12-05

CATEGORIES = [
    ("家居", "收纳整理"),
    ("家居", "灯具照明"),
    ("户外", "露营装备"),
    ("户外", "骑行配件"),
    ("运动", "健身器材"),
    ("厨房", "咖啡器具"),
]
SHOPS = ["SHOP-US-01", "SHOP-US-02"]
WAREHOUSES = ["WH-US-W", "WH-US-E"]

# 1. 初始化 50 个商品基础档案
skus = []
for i in range(1, 51):
    sku_code = f"SKU-{i:03d}"
    cat_l1, cat_l2 = CATEGORIES[i % len(CATEGORIES)]
    list_price = round(random.uniform(35.0, 145.0), 2)
    purchase_cost = round(list_price * random.uniform(0.22, 0.35), 2)
    fba_fee = round(random.uniform(4.5, 11.5), 2)
    skus.append({
        "sku_code": sku_code,
        "cat_l1": cat_l1,
        "cat_l2": cat_l2,
        "list_price": list_price,
        "purchase_cost": purchase_cost,
        "fba_fee": fba_fee,
    })

def maybe_dirty_sku(sku_code, prob=0.05):
    if random.random() < prob:
        return f"  {sku_code.lower()} "
    return sku_code

def write_csv(filename, headers, rows):
    path = os.path.join(OUT_DIR, filename)
    with open(path, "w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(headers)
        writer.writerows(rows)
    return len(rows)

# ---------------------------------------------------------
# 文件 1：商品成本与类目每日增量变更表（ods_sku_cost_inc.csv）
# ---------------------------------------------------------
cost_rows = []
# Day 1: 50 个 SKU 初始全量
for s in skus:
    cost_rows.append([
        s["sku_code"], s["cat_l1"], s["cat_l2"],
        f"{s['purchase_cost']:.2f}", f"{s['fba_fee']:.2f}",
        START_DATE.strftime("%Y-%m-%d"),
    ])

# Day 15 (2026-11-15): SKU-001 ~ SKU-010 采购价 +3.00, FBA 费 +0.50
for s in skus[:10]:
    s["purchase_cost"] = round(s["purchase_cost"] + 3.00, 2)
    s["fba_fee"] = round(s["fba_fee"] + 0.50, 2)
    cost_rows.append([
        maybe_dirty_sku(s["sku_code"], 0.3), s["cat_l1"], s["cat_l2"],
        f"{s['purchase_cost']:.2f}", f"{s['fba_fee']:.2f}",
        "2026-11-15",
    ])

# Day 25 (2026-11-25): SKU-001 ~ SKU-005 采购价 -1.50
for s in skus[:5]:
    s["purchase_cost"] = round(s["purchase_cost"] - 1.50, 2)
    cost_rows.append([
        s["sku_code"], s["cat_l1"], s["cat_l2"],
        f"{s['purchase_cost']:.2f}", f"{s['fba_fee']:.2f}",
        "2026-11-25",
    ])

cnt_cost = write_csv(
    "ods_sku_cost_inc.csv",
    ["sku_code", "category_l1", "category_l2", "purchase_cost", "fba_fee", "dt"],
    cost_rows,
)

# ---------------------------------------------------------
# 文件 2：订单明细推送流水表（ods_erp_order_item.csv）
# ---------------------------------------------------------
order_rows = []
log_id = 1
order_id = 100001
stat_dup = 0
stat_dirty_sku = 0
stat_test = 0

for d_idx in range(NUM_DAYS):
    cur_date = START_DATE + timedelta(days=d_idx)
    dt_str = cur_date.strftime("%Y-%m-%d")

    # 每天生成 240 ~ 280 笔订单明细
    daily_orders = random.randint(240, 280)
    for _ in range(daily_orders):
        sku_obj = random.choice(skus)
        sku = sku_obj["sku_code"]

        # 刻意制造断销（SKU-003）与近 7 天零动销滞销（SKU-004）
        if sku == "SKU-003" and date(2026, 11, 30) <= cur_date <= date(2026, 12, 2):
            continue
        if sku == "SKU-004" and cur_date >= date(2026, 11, 29):
            continue

        shop_id = random.choice(SHOPS)
        wh_id = random.choice(WAREHOUSES)
        sale_qty = random.choices([1, 2, 3], weights=[75, 20, 5])[0]
        # SKU-001 为主力爆款，保持高销量
        if sku == "SKU-001":
            sale_qty = random.randint(2, 4)

        discount = random.uniform(0.88, 1.0)
        pay_amount = round(sku_obj["list_price"] * sale_qty * discount, 2)
        is_test = 1 if random.random() < 0.02 else 0
        if is_test == 1:
            stat_test += 1

        final_status = "refund" if random.random() < 0.08 else "paid"
        refund_amt = pay_amount if final_status == "refund" else 0.00

        sec = random.randint(0, 82000)
        order_dt_obj = datetime.combine(cur_date, datetime.min.time()) + timedelta(seconds=sec)
        order_time = order_dt_obj.strftime("%Y-%m-%d %H:%M:%S")

        # 4% 概率重复推送：先推一条旧状态 pending，30 分钟后再推最终状态
        if random.random() < 0.04:
            stat_dup += 1
            dirty_first = maybe_dirty_sku(sku, 0.5)
            if dirty_first != sku:
                stat_dirty_sku += 1
            upd_1 = (order_dt_obj + timedelta(minutes=5)).strftime("%Y-%m-%d %H:%M:%S")
            order_rows.append([
                log_id, order_id, dirty_first, shop_id, wh_id,
                "pending", is_test, sale_qty, f"{pay_amount:.2f}", "0.00",
                order_time, upd_1, dt_str,
            ])
            log_id += 1

        sku_out = maybe_dirty_sku(sku, 0.05)
        if sku_out != sku:
            stat_dirty_sku += 1
        upd_final = (order_dt_obj + timedelta(minutes=30)).strftime("%Y-%m-%d %H:%M:%S")
        order_rows.append([
            log_id, order_id, sku_out, shop_id, wh_id,
            final_status, is_test, sale_qty, f"{pay_amount:.2f}", f"{refund_amt:.2f}",
            order_time, upd_final, dt_str,
        ])
        log_id += 1
        order_id += 1

cnt_orders = write_csv(
    "ods_erp_order_item.csv",
    [
        "log_id", "order_id", "sku_code", "shop_id", "warehouse_id",
        "status", "is_test", "sale_qty", "pay_amount", "refund_amt",
        "order_time", "update_time", "dt",
    ],
    order_rows,
)

# ---------------------------------------------------------
# 文件 3：站内广告日明细表（ods_ppc_daily.csv）
# ---------------------------------------------------------
ppc_rows = []
for d_idx in range(NUM_DAYS):
    cur_date = START_DATE + timedelta(days=d_idx)
    dt_str = cur_date.strftime("%Y-%m-%d")
    for s in skus:
        sku = s["sku_code"]
        if sku == "SKU-004" and cur_date >= date(2026, 11, 29):
            continue
        impressions = random.randint(400, 4500)
        clicks = random.randint(5, max(6, int(impressions * 0.04)))
        cpc = random.uniform(0.45, 1.85)
        ad_spend = round(clicks * cpc, 2)
        ppc_rows.append([
            f"AG-{sku[-3:]}", maybe_dirty_sku(sku, 0.03),
            random.choice(SHOPS), impressions, clicks, f"{ad_spend:.2f}", dt_str,
        ])

cnt_ppc = write_csv(
    "ods_ppc_daily.csv",
    ["ad_group_id", "sku_code", "shop_id", "impressions", "clicks", "ad_spend", "dt"],
    ppc_rows,
)

# ---------------------------------------------------------
# 文件 4：FBA 每日仓库库存快照表（ods_fba_stock_daily.csv）
# ---------------------------------------------------------
stock_rows = []
for d_idx in range(NUM_DAYS):
    cur_date = START_DATE + timedelta(days=d_idx)
    dt_str = cur_date.strftime("%Y-%m-%d")
    for s in skus:
        sku = s["sku_code"]
        for wh in WAREHOUSES:
            if sku == "SKU-001" and cur_date >= date(2026, 12, 3):
                avail = random.randint(15, 25)   # 爆款低库存 -> 触发红灯紧急补货
                inbound = 200
            elif sku == "SKU-004":
                avail = 180                      # 滞销高库存 -> 触发滞销风险
                inbound = 0
            else:
                avail = random.randint(40, 350)
                inbound = random.choice([0, 0, 100, 200])
            stock_rows.append([wh, sku, avail, inbound, dt_str])

cnt_stock = write_csv(
    "ods_fba_stock_daily.csv",
    ["warehouse_id", "sku_code", "available_qty", "inbound_qty", "dt"],
    stock_rows,
)

# ---------------------------------------------------------
# 文件 5：头程货件履约节点事件表（ods_shipment_events.csv）
# ---------------------------------------------------------
ship_rows = []
for i in range(1, 41):
    ship_id = f"SHP-2026-{i:03d}"
    sku = skus[(i - 1) % 30]["sku_code"]
    wh = WAREHOUSES[i % 2]
    qty = random.choice([200, 300, 500])

    d_ready = START_DATE + timedelta(days=random.randint(0, 30))
    d_depart = d_ready + timedelta(days=random.randint(2, 4))
    d_customs = d_depart + timedelta(days=random.randint(8, 15))
    d_recv = d_customs + timedelta(days=random.randint(2, 5))

    milestones = [
        ("ready", d_ready),
        ("depart", d_depart),
        ("customs_clear", d_customs),
        ("received", d_recv),
    ]
    for ev_type, ev_date in milestones:
        if ev_date <= END_DATE:
            ev_time = f"{ev_date.strftime('%Y-%m-%d')} {random.randint(8, 18):02d}:00:00"
            ship_rows.append([
                ship_id, sku, wh, qty, ev_type, ev_time, ev_date.strftime("%Y-%m-%d")
            ])

cnt_ship = write_csv(
    "ods_shipment_events.csv",
    ["shipment_id", "sku_code", "warehouse_id", "qty", "event_type", "event_time", "dt"],
    ship_rows,
)

print("=== 阶段 1 原始数据生成完成 ===")
print(f"输出目录: {OUT_DIR}")
print(f"1. ods_sku_cost_inc.csv   : {cnt_cost} 行")
print(f"2. ods_erp_order_item.csv : {cnt_orders} 行 (含重复推送 {stat_dup} 笔 / 脏SKU {stat_dirty_sku} 行 / 测试单 {stat_test} 笔)")
print(f"3. ods_ppc_daily.csv      : {cnt_ppc} 行")
print(f"4. ods_fba_stock_daily.csv: {cnt_stock} 行")
print(f"5. ods_shipment_events.csv: {cnt_ship} 行")