"""
============================================================
 PRCL-01 Data Warehousing Project
 File: etl_pipeline.py
 Description: Extracts data from MySQL source (datamites_sql),
              transforms (imputes NULLs, cleans data),
              and loads into PostgreSQL data warehouse.
============================================================
"""

import os
import time
import pymysql
import psycopg2
import pandas as pd
import numpy as np
from datetime import datetime

# ── Retry helper ────────────────────────────────────────────
def wait_for_db(connect_fn, name, retries=10, delay=5):
    for attempt in range(1, retries + 1):
        try:
            conn = connect_fn()
            print(f"[OK] Connected to {name}")
            return conn
        except Exception as e:
            print(f"[WAIT] {name} not ready (attempt {attempt}/{retries}): {e}")
            time.sleep(delay)
    raise RuntimeError(f"Could not connect to {name} after {retries} attempts.")

# ── Source DB connection (MySQL) ─────────────────────────────
def get_source_conn():
    return pymysql.connect(
        host     = os.getenv("SOURCE_HOST", "18.136.157.135"),
        user     = os.getenv("SOURCE_USER", "dm_user_sql"),
        password = os.getenv("SOURCE_PASS", "37z49REb$nK@nlpV!vJ"),
        db       = os.getenv("SOURCE_DB",   "datamites_sql"),
        port     = int(os.getenv("SOURCE_PORT", "3306")),
        charset  = "utf8mb4",
        cursorclass = pymysql.cursors.DictCursor,
        connect_timeout = 10
    )

# ── Warehouse DB connection (PostgreSQL) ────────────────────
def get_dw_conn():
    return psycopg2.connect(
        host     = os.getenv("DW_HOST",  "dw_postgres"),
        user     = os.getenv("DW_USER",  "dw_user"),
        password = os.getenv("DW_PASS",  "dw_password"),
        dbname   = os.getenv("DW_DB",    "datawarehouse"),
        port     = int(os.getenv("DW_PORT", "5432")),
        connect_timeout = 10
    )

# ═══════════════════════════════════════════════════════════
#  EXTRACT
# ═══════════════════════════════════════════════════════════
def extract(src_conn, query, label="table"):
    print(f"  [EXTRACT] {label} ...")
    df = pd.read_sql(query, src_conn)
    # Normalize column names immediately after extract
    df.columns = [c.lower().strip().replace(" ", "_").replace("-", "_") for c in df.columns]
    print(f"  [EXTRACT] {label}: {len(df)} rows, columns: {list(df.columns)}")
    return df

# ═══════════════════════════════════════════════════════════
#  TRANSFORM - NULL Imputation
# ═══════════════════════════════════════════════════════════
def impute_sales(df):
    before = df.isnull().sum().sum()

    for col in ["sales", "quantity", "discount", "profit"]:
        if col in df.columns:
            df[col] = pd.to_numeric(df[col], errors="coerce")

    if "sales"    in df.columns: df["sales"]    = df["sales"].fillna(0.0)
    if "quantity" in df.columns: df["quantity"] = df["quantity"].fillna(1).astype(int)
    if "discount" in df.columns: df["discount"] = df["discount"].fillna(0.0)
    if "profit"   in df.columns: df["profit"]   = df["profit"].fillna(0.0)

    for col in ["city", "state", "country", "region"]:
        if col in df.columns:
            df[col] = df[col].fillna("Unknown")

    if "ship_mode"    in df.columns: df["ship_mode"]    = df["ship_mode"].fillna("Standard Class")
    if "category"     in df.columns: df["category"]     = df["category"].fillna("Uncategorized")
    if "sub_category" in df.columns: df["sub_category"] = df["sub_category"].fillna("Uncategorized")

    after = df.isnull().sum().sum()
    print(f"  [TRANSFORM] sales: NULLs before={before}, after={after}")
    return df

def impute_employees(df):
    before = df.isnull().sum().sum()

    if "manager_id" in df.columns:
        df["manager_id"] = df["manager_id"].fillna(0).astype(int)

    if "salary" in df.columns:
        df["salary"] = pd.to_numeric(df["salary"], errors="coerce")
        if "department" in df.columns:
            dept_avg = df.groupby("department")["salary"].transform("mean")
            df["salary"] = df["salary"].fillna(dept_avg)
        df["salary"] = df["salary"].fillna(df["salary"].mean())
        df["salary"] = df["salary"].fillna(0.0)

    if "hire_date" in df.columns:
        df["hire_date"] = pd.to_datetime(df["hire_date"], errors="coerce")
        df["hire_date"] = df["hire_date"].fillna(pd.Timestamp("1900-01-01"))

    for col in ["job_title", "department", "emp_name"]:
        if col in df.columns:
            df[col] = df[col].fillna("Unknown")

    after = df.isnull().sum().sum()
    print(f"  [TRANSFORM] employees: NULLs before={before}, after={after}")
    return df

def impute_generic(df, label="table"):
    before = df.isnull().sum().sum()
    for col in df.select_dtypes(include="object").columns:
        df[col] = df[col].fillna("Unknown")
    for col in df.select_dtypes(include=[np.number]).columns:
        df[col] = df[col].fillna(0)
    after = df.isnull().sum().sum()
    print(f"  [TRANSFORM] {label}: NULLs before={before}, after={after}")
    return df

# ═══════════════════════════════════════════════════════════
#  LOAD
# ═══════════════════════════════════════════════════════════
def load_to_dw(dw_conn, df, table_name, batch_size=500):
    if df.empty:
        print(f"  [LOAD] {table_name}: DataFrame is empty, skipping.")
        return

    cursor = dw_conn.cursor()
    cols         = list(df.columns)
    placeholders = ", ".join(["%s"] * len(cols))
    col_list     = ", ".join(cols)
    sql = f"INSERT INTO {table_name} ({col_list}) VALUES ({placeholders})"

    loaded = 0
    rows   = [tuple(r) for r in df.itertuples(index=False, name=None)]

    for i in range(0, len(rows), batch_size):
        batch = rows[i : i + batch_size]
        cursor.executemany(sql, batch)
        dw_conn.commit()
        loaded += len(batch)
        print(f"  [LOAD] {table_name}: {loaded}/{len(rows)} rows inserted")

    cursor.close()
    print(f"  [LOAD] {table_name}: COMPLETE ({loaded} rows)")

# ═══════════════════════════════════════════════════════════
#  INITIALISE WAREHOUSE SCHEMA
# ═══════════════════════════════════════════════════════════
def init_schema(dw_conn):
    sql_path = os.path.join(os.path.dirname(__file__), "create_warehouse.sql")
    if os.path.exists(sql_path):
        print("[SCHEMA] Initialising warehouse schema ...")
        with open(sql_path, "r") as f:
            sql = f.read()
        cursor = dw_conn.cursor()
        for stmt in sql.split(";"):
            stmt = stmt.strip()
            if stmt and not stmt.startswith("--") and not stmt.startswith("SELECT"):
                try:
                    cursor.execute(stmt)
                    dw_conn.commit()
                except Exception as e:
                    dw_conn.rollback()
        cursor.close()
        print("[SCHEMA] Schema initialised.")
    else:
        print("[SCHEMA] create_warehouse.sql not found – assuming schema already exists.")

# ═══════════════════════════════════════════════════════════
#  MAIN ETL ORCHESTRATION
# ═══════════════════════════════════════════════════════════
def main():
    start = datetime.now()
    print("=" * 60)
    print(" PRCL-01 ETL Pipeline Starting")
    print(f" {start.strftime('%Y-%m-%d %H:%M:%S')}")
    print("=" * 60)

    print("\n[CONNECT] Source MySQL ...")
    src_conn = wait_for_db(get_source_conn, "MySQL Source", retries=12, delay=5)

    print("\n[CONNECT] Warehouse PostgreSQL ...")
    dw_conn  = wait_for_db(get_dw_conn, "PostgreSQL Warehouse", retries=12, delay=5)

    print()
    init_schema(dw_conn)

    # ETL: sales → fact_sales
    print("\n── ETL: sales ──────────────────────────────────────────")
    sales_df = extract(src_conn, "SELECT * FROM sales", "sales")
    sales_df = impute_sales(sales_df)
    load_to_dw(dw_conn, sales_df, "fact_sales")

    # ETL: employees → dim_employee
    print("\n── ETL: employees ──────────────────────────────────────")
    try:
        emp_df = extract(src_conn, "SELECT * FROM employees", "employees")
        emp_df = impute_employees(emp_df)
        load_to_dw(dw_conn, emp_df, "dim_employee")
    except Exception as e:
        print(f"  [WARN] employees table error: {e}")

    # ETL: Dimension tables
    dim_map = {
        "customers":   "dim_customer",
        "products":    "dim_product",
        "regions":     "dim_region",
        "orders":      "dim_orders",
        "order_items": "dim_order_items",
    }
    for src_tbl, dw_tbl in dim_map.items():
        print(f"\n── ETL: {src_tbl} ──────────────────────────────────────")
        try:
            df = extract(src_conn, f"SELECT * FROM {src_tbl}", src_tbl)
            df = impute_generic(df, src_tbl)
            load_to_dw(dw_conn, df, dw_tbl)
        except Exception as e:
            print(f"  [WARN] {src_tbl} table not found or error: {e}")
            print(f"  [SKIP] Skipping {src_tbl} – table may not exist in source.")

    src_conn.close()
    dw_conn.close()

    elapsed = (datetime.now() - start).total_seconds()
    print("\n" + "=" * 60)
    print(f" ETL Pipeline COMPLETE in {elapsed:.1f} seconds")
    print("=" * 60)

if __name__ == "__main__":
    main()
