import os
import re
import subprocess
import sys
import time
import pymysql
from db_config import MYSQL_CONFIG

# 统一锚定项目根目录（与 02_load_ods.py 保持一致）
SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
BASE_DIR = os.path.dirname(SCRIPTS_DIR)
SQL_DIR = os.path.join(BASE_DIR, "sql")


def split_sql(sql_text):
    """去掉整行 -- 注释后按分号拆分成单条 SQL"""
    lines = [
        line for line in sql_text.splitlines()
        if not line.strip().startswith("--")
    ]
    cleaned = "\n".join(lines)
    return [stmt.strip() for stmt in cleaned.split(";") if stmt.strip()]


def run_sql_statements(cur, sql_text):
    """在同一个游标会话里按顺序执行多条 SQL"""
    for stmt in split_sql(sql_text):
        cur.execute(stmt)

def step_load_ods():
    """直接复用现有的 02_load_ods.py 完成 ODS 幂等入库"""
    ods_script = os.path.join(SCRIPTS_DIR, "02_load_ods.py")
    subprocess.run([sys.executable, ods_script], check=True)


def step_build_dim_zip(cur):
    """自动读取 ods_sku_cost_inc 中的所有变更日期，循环驱动拉链表 ETL"""
    cur.execute("SELECT DISTINCT dt FROM ods_sku_cost_inc ORDER BY dt")
    dates = [str(row[0]) for row in cur.fetchall()]
    if not dates:
        raise RuntimeError("ods_sku_cost_inc 无数据，无法构建拉链表")

    sql_path = os.path.join(SQL_DIR, "02_dim_sku_zip_etl.sql")
    with open(sql_path, "r", encoding="utf-8") as f:
        template_sql = f.read()

    # 先清空拉链表，保证每次重跑都是干净全量重建（幂等）
    cur.execute("TRUNCATE TABLE dim_sku_cost_zip")

    for do_date in dates:
        # 用正则替换掉脚本里的 SET @do_date = '...'，不管你上次停在哪个日期都能匹配
        patched_sql, replaced_cnt = re.subn(
            r"SET\s+@do_date\s*=\s*'[^']*'\s*;",
            f"SET @do_date = '{do_date}';",
            template_sql,
            count=1,
            flags=re.IGNORECASE,
        )
        if replaced_cnt != 1:
            raise ValueError("在 02_dim_sku_zip_etl.sql 中未找到 SET @do_date 语句")

        run_sql_statements(cur, patched_sql)
        print(f"  -> 拉链表已处理变更日: {do_date}")

def step_run_dqc(cur):
    """执行 05_dqc_check.sql，自动汇总所有带 status 列的检查项，有 FAIL 直接熔断"""
    sql_path = os.path.join(SQL_DIR, "05_dqc_check.sql")
    with open(sql_path, "r", encoding="utf-8") as f:
        sql_text = f.read()

    pass_cnt = 0
    fail_items = []

    for stmt in split_sql(sql_text):
        cur.execute(stmt)
        # USE 语句没有结果集，cur.description 为 None，直接跳过
        if not cur.description:
            continue

        col_names = [desc[0].lower() for desc in cur.description]
        # 检查 5a/5b/5c 没有 status 列，只用来人工查看，不参与自动熔断
        if "status" not in col_names:
            continue

        status_idx = col_names.index("status")
        for row in cur.fetchall():
            if row[status_idx] == "PASS":
                pass_cnt += 1
            else:
                fail_items.append(row)

    print(f"  -> DQC 稽核完成：通过 {pass_cnt} 项，失败 {len(fail_items)} 项")
    if fail_items:
        for item in fail_items:
            print(f"  [FAIL] {item}")
        raise RuntimeError("DQC 断言未通过，调度任务已熔断终止！")

def run_pipeline():
    start_time = time.time()
    print("=== 开始执行数仓全链路调度 ===")

    print("[1/5] 加载 ODS 原始数据...")
    step_load_ods()

    conn = pymysql.connect(**MYSQL_CONFIG)
    try:
        with conn.cursor() as cur:
            print("[2/5] 动态循环构建商品成本拉链表 (DIM)...")
            step_build_dim_zip(cur)
            conn.commit()

            print("[3/5] 加工明细层事实表 (DWD)...")
            dwd_path = os.path.join(SQL_DIR, "03_dwd_etl.sql")
            with open(dwd_path, "r", encoding="utf-8") as f:
                run_sql_statements(cur, f.read())
            conn.commit()

            print("[4/5] 加工汇总层与应用层 (DWS & ADS)...")
            dws_path = os.path.join(SQL_DIR, "04_dws_ads_etl.sql")
            with open(dws_path, "r", encoding="utf-8") as f:
                run_sql_statements(cur, f.read())
            conn.commit()

            print("[5/5] 执行数据质量稽核 (DQC)...")
            step_run_dqc(cur)

        elapsed = time.time() - start_time
        print(f"=== 全链路调度成功，总耗时 {elapsed:.2f} 秒 ===")
    except Exception as exc:
        conn.rollback()
        print(f"[ERROR] 调度失败，已终止：{exc}", file=sys.stderr)
        sys.exit(1)
    finally:
        conn.close()


if __name__ == "__main__":
    run_pipeline()