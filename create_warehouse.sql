-- ============================================================
--  PRCL-01 Data Warehousing Project
--  File: create_warehouse.sql
--  Description: Creates all warehouse schemas, tables,
--               and indexes in PostgreSQL
-- ============================================================

-- ── Drop existing tables (safe re-run) ──────────────────────
DROP TABLE IF EXISTS fact_sales    CASCADE;
DROP TABLE IF EXISTS dim_customer  CASCADE;
DROP TABLE IF EXISTS dim_product   CASCADE;
DROP TABLE IF EXISTS dim_region    CASCADE;
DROP TABLE IF EXISTS dim_date      CASCADE;
DROP TABLE IF EXISTS dim_shipmode  CASCADE;
DROP TABLE IF EXISTS dim_employee  CASCADE;

-- ============================================================
--  DIMENSION: dim_region
-- ============================================================
CREATE TABLE dim_region (
    region_id   SERIAL       PRIMARY KEY,
    region_name VARCHAR(50)  NOT NULL,
    country     VARCHAR(100) NOT NULL DEFAULT 'United States'
);

-- ============================================================
--  DIMENSION: dim_customer
-- ============================================================
CREATE TABLE dim_customer (
    customer_id   SERIAL       PRIMARY KEY,
    customer_name VARCHAR(100),
    segment       VARCHAR(50),
    city          VARCHAR(100) DEFAULT 'Unknown',
    state         VARCHAR(100) DEFAULT 'Unknown',
    postal_code   VARCHAR(20),
    region_id     INT          REFERENCES dim_region(region_id)
);

-- ============================================================
--  DIMENSION: dim_product
-- ============================================================
CREATE TABLE dim_product (
    product_id   SERIAL       PRIMARY KEY,
    product_name VARCHAR(200),
    category     VARCHAR(100) DEFAULT 'Uncategorized',
    sub_category VARCHAR(100) DEFAULT 'Uncategorized',
    unit_price   DECIMAL(10,2)
);

-- ============================================================
--  DIMENSION: dim_date
-- ============================================================
CREATE TABLE dim_date (
    date_id   SERIAL PRIMARY KEY,
    full_date DATE,
    year      INT,
    quarter   INT,
    month     INT,
    day       INT,
    week      INT
);

-- ============================================================
--  DIMENSION: dim_shipmode
-- ============================================================
CREATE TABLE dim_shipmode (
    shipmode_id    SERIAL      PRIMARY KEY,
    ship_mode_name VARCHAR(50) UNIQUE NOT NULL
);

INSERT INTO dim_shipmode (ship_mode_name) VALUES
    ('Standard Class'),
    ('Second Class'),
    ('First Class'),
    ('Same Day');

-- ============================================================
--  FACT: fact_sales
-- ============================================================
CREATE TABLE fact_sales (
    sale_id      SERIAL        PRIMARY KEY,
    customer_id  INT           REFERENCES dim_customer(customer_id),
    product_id   INT           REFERENCES dim_product(product_id),
    region_id    INT           REFERENCES dim_region(region_id),
    date_id      INT           REFERENCES dim_date(date_id),
    shipmode_id  INT           REFERENCES dim_shipmode(shipmode_id),
    -- Denormalised columns for fast analytics
    ship_mode    VARCHAR(50)   DEFAULT 'Standard Class',
    segment      VARCHAR(50),
    city         VARCHAR(100)  DEFAULT 'Unknown',
    state        VARCHAR(100)  DEFAULT 'Unknown',
    postal_code  VARCHAR(20),
    region       VARCHAR(50),
    category     VARCHAR(100)  DEFAULT 'Uncategorized',
    sub_category VARCHAR(100)  DEFAULT 'Uncategorized',
    sales        DECIMAL(12,4) DEFAULT 0.0,
    quantity     INT           DEFAULT 1,
    discount     DECIMAL(5,4)  DEFAULT 0.0,
    profit       DECIMAL(12,4)
);

-- ============================================================
--  HR DIMENSION: dim_employee
-- ============================================================
CREATE TABLE dim_employee (
    emp_id     SERIAL        PRIMARY KEY,
    emp_name   VARCHAR(100),
    job_title  VARCHAR(100),
    department VARCHAR(100),
    manager_id INT           DEFAULT 0,   -- 0 = top of hierarchy (CEO)
    hire_date  DATE          DEFAULT '1900-01-01',
    salary     DECIMAL(12,2) DEFAULT 0.00
);

-- ============================================================
--  INDEXES for query performance
-- ============================================================
CREATE INDEX idx_fact_sales_city         ON fact_sales(city);
CREATE INDEX idx_fact_sales_segment      ON fact_sales(segment);
CREATE INDEX idx_fact_sales_category     ON fact_sales(category);
CREATE INDEX idx_fact_sales_sub_category ON fact_sales(sub_category);
CREATE INDEX idx_fact_sales_discount     ON fact_sales(discount);
CREATE INDEX idx_dim_employee_manager    ON dim_employee(manager_id);
CREATE INDEX idx_dim_employee_hire_date  ON dim_employee(hire_date);

-- ============================================================
--  VERIFICATION
-- ============================================================
SELECT table_name, 'created' AS status
FROM   information_schema.tables
WHERE  table_schema = 'public'
ORDER  BY table_name;
