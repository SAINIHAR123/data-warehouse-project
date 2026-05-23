import pandas as pd
import psycopg2

df = pd.read_csv('database.csv')
df.columns = [c.lower().strip().replace(' ', '_').replace('-', '_') for c in df.columns]
print(f"Loaded CSV: {len(df)} rows")
print(f"Columns: {list(df.columns)}")

conn = psycopg2.connect(
    host='127.0.0.1',
    user='dw_user',
    password='dw_password',
    dbname='datawarehouse',
    port=5432
)
cursor = conn.cursor()
cursor.execute("TRUNCATE TABLE fact_sales;")

rows = [tuple(row) for _, row in df.iterrows()]
cursor.executemany("""
    INSERT INTO fact_sales(ship_mode, segment, country, city, state,
    postal_code, region, category, sub_category, sales, quantity, discount, profit)
    VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
""", rows)

conn.commit()
print(f"Successfully loaded {len(df)} rows into fact_sales.")
conn.close()
