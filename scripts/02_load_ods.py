import csv
import os
import pymysql
from db_config import MYSQL_CONFIG

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW_DIR = os.path.join(BASE_DIR, "data", "raw")

TABLES = [
    ("ods_sku_cost_inc", "ods_sku_cost_inc.csv"),
    ("ods_erp_order_item", "ods_erp_order_item.csv"),
    ("ods_ppc_daily", "ods_ppc_daily.csv"),
    ("ods_fba_stock_daily", "ods_fba_stock_daily.csv"),
    ("ods_shipment_events", "ods_shipment_events.csv"),
]

def load_all_ods():
    conn = pymysql.connect(**MYSQL_CONFIG)
    try:
        with conn.cursor() as cur:
            for table_name, csv_file in TABLES:
                file_path = os.path.join(RAW_DIR, csv_file)
                with open(file_path, "r", encoding="utf-8") as f:
                    reader = csv.reader(f)
                    headers = next(reader)
                    rows = list(reader)

                cols = ", ".join(headers)
                placeholders = ", ".join(["%s"] * len(headers))
                insert_sql = f"INSERT INTO {table_name} ({cols}) VALUES ({placeholders})"

                # 幂等重跑：先清空旧数据再批量写入
                cur.execute(f"TRUNCATE TABLE {table_name}")
                batch_size = 1000
                for i in range(0, len(rows), batch_size):
                    cur.executemany(insert_sql, rows[i : i + batch_size])

                conn.commit()
                print(f"[成功] {table_name:<22} <- 导入 {len(rows)} 行")
    finally:
        conn.close()

if __name__ == "__main__":
    load_all_ods()