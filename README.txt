============================================================
 PRCL-01: Data Warehousing Project
 README – How to Run the Project
============================================================

PROJECT STRUCTURE
-----------------
data-warehouse-project/
├── docker-compose.yml       ← Start everything with one command
├── Dockerfile               ← Builds the Python ETL container
├── etl_pipeline.py          ← ETL: Extract → Transform → Load
├── create_warehouse.sql     ← Warehouse DDL (tables, indexes)
├── analytical_queries.sql   ← All 5 required SQL queries
├── requirements.txt         ← Python dependencies
└── README.txt               ← This file


PREREQUISITES
-------------
1. Docker Desktop installed:
   https://www.docker.com/products/docker-desktop/

2. Docker Compose v2+ (included with Docker Desktop)

3. Internet access to:
   - Pull postgres:15 image from Docker Hub
   - Connect to source MySQL at 18.136.157.135:3306

4. Ports 5432 must be free on your machine


QUICK START – Step by Step
--------------------------

Step 1: Open a terminal and navigate to the project folder
   cd data-warehouse-project

Step 2: Start the warehouse database
   docker-compose up -d warehouse_db

Step 3: Wait ~15 seconds for PostgreSQL to initialise,
        then run the ETL pipeline
   docker-compose run etl_runner

   You will see output like:
     [CONNECT] Source MySQL ...
     [OK] Connected to MySQL Source
     [CONNECT] Warehouse PostgreSQL ...
     [OK] Connected to PostgreSQL Warehouse
     [SCHEMA] Initialising warehouse schema ...
     [EXTRACT] sales: 1000 rows, 13 columns
     [LOAD] fact_sales: COMPLETE (1000 rows)
     ETL Pipeline COMPLETE in X.X seconds

Step 4: Connect to the warehouse to run queries
   docker exec -it warehouse_postgres psql -U dw_user -d warehouse

Step 5: Inside psql, run the analytical queries
   \i /docker-entrypoint-initdb.d/01_create_warehouse.sql
   -- OR paste queries from analytical_queries.sql manually

Step 6: To exit psql
   \q

Step 7: To stop all containers
   docker-compose down

Step 8: To stop AND remove all data volumes (full reset)
   docker-compose down -v


RUNNING QUERIES DIRECTLY
-------------------------
After the ETL completes, you can run specific queries:

  docker exec -it warehouse_postgres psql -U dw_user -d warehouse \
    -c "SELECT city, ROUND(SUM(sales)::NUMERIC,2) AS revenue FROM fact_sales GROUP BY city ORDER BY revenue DESC LIMIT 3;"


VERIFYING THE ETL
-----------------
Check row counts after loading:

  docker exec -it warehouse_postgres psql -U dw_user -d warehouse \
    -c "SELECT relname AS table_name, n_live_tup AS row_count FROM pg_stat_user_tables ORDER BY relname;"


NULL IMPUTATION SUMMARY
-----------------------
Column            | Strategy Applied
------------------|-----------------------------------------
sales             | Filled with 0.0 (no revenue = zero)
quantity          | Filled with 1 (minimum order)
discount          | Filled with 0.0 (no discount)
profit            | Filled with 0.0 (unknown = break-even)
city / state      | Filled with 'Unknown'
ship_mode         | Filled with 'Standard Class'
category          | Filled with 'Uncategorized'
sub_category      | Filled with 'Uncategorized'
emp.manager_id    | Filled with 0 (top-level, no manager)
emp.salary        | Filled with department average, then overall mean
emp.hire_date     | Filled with '1900-01-01' (sentinel for unknown)
emp.job_title     | Filled with 'Unknown'


ANALYTICAL QUERIES – SUMMARY OF RESULTS
-----------------------------------------
Q1. Top 3 cities by revenue:
    1. New York City  – $23,999.37
    2. Philadelphia   – $16,484.99
    3. San Francisco  – $12,418.40

Q2. Percentage of top customers for 50% revenue:
    10 out of 174 cities = 5.7%
    (Classic Pareto principle – small % drives most revenue)

Q3. Discount recommendations:
    SAFE:     Copiers, Accessories, Chairs (high profit margin)
    CAUTION:  Phones, Binders, Appliances
    AVOID:    Machines, Tables, Bookcases (already at a loss)

Q4. Employee hierarchy:
    Uses Recursive CTE starting from manager_id = 0 (top level)
    Shows full reporting chain with indentation per level

Q5. First employee hired:
    Query uses MIN(hire_date) excluding sentinel '1900-01-01'
    Result depends on actual employee data in source DB


TROUBLESHOOTING
---------------
Problem: Cannot connect to source database
Solution: Ensure 18.136.157.135:3306 is reachable from your network.
          Check firewall / VPN settings.

Problem: Port 5432 already in use
Solution: Stop local PostgreSQL service:
            sudo service postgresql stop   (Linux/Mac)
            net stop postgresql-x64-15     (Windows)
          Or change the port in docker-compose.yml.

Problem: ETL fails mid-way
Solution: Run:  docker-compose down -v
          Then: docker-compose up -d warehouse_db
          Wait 15 sec, then: docker-compose run etl_runner

Problem: Table does not exist error
Solution: The DDL may not have auto-run. Execute manually:
          docker exec -i warehouse_postgres psql -U dw_user -d warehouse < create_warehouse.sql
          Then re-run: docker-compose run etl_runner


WAREHOUSE ARCHITECTURE
----------------------
Design Pattern: Star Schema (Two separate logical DBs)

sales_dw (Sales Analytics):
  FACT:       fact_sales
  DIMENSIONS: dim_customer, dim_product, dim_region,
              dim_date, dim_shipmode

hr_dw (HR Analytics):
  TABLE:      dim_employee (with self-referencing manager hierarchy)

============================================================
 End of README
============================================================
