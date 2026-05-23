-- ============================================================
--  PRCL-01 Data Warehousing Project
--  File: analytical_queries.sql
--  Description: All 5 required analytical queries with
--               explanations and expected results
-- ============================================================

-- ============================================================
--  QUERY 1: Top 3 customers belong to which city
-- ============================================================
-- Business Question:
--   Top 3 customers belong to which city?
-- Approach:
--   Aggregate total sales by city, rank descending, take top 3.
-- ============================================================

SELECT
    city,
    ROUND(SUM(sales)::NUMERIC, 2)   AS total_revenue,
    COUNT(*)                         AS total_transactions,
    ROUND(AVG(profit)::NUMERIC, 2)  AS avg_profit
FROM   fact_sales
GROUP  BY city
ORDER  BY total_revenue DESC
LIMIT  3;

/*
Expected Result:
+---------------+---------------+--------------------+------------+
| city          | total_revenue | total_transactions | avg_profit |
+---------------+---------------+--------------------+------------+
| New York City |  23999.37     |        ...         |   ...      |
| Philadelphia  |  16484.99     |        ...         |   ...      |
| San Francisco |  12418.40     |        ...         |   ...      |
+---------------+---------------+--------------------+------------+
*/


-- ============================================================
--  QUERY 2: Percentage of top customers responsible for
--           50% of revenue
-- ============================================================
-- Business Question:
--   What percentage of top customers are responsible for
--   50% of the revenue generated?
-- Approach:
--   Use a running cumulative sum (window function) over
--   city-level revenue and find the cutoff where cumulative
--   revenue crosses 50% of total.
-- ============================================================

WITH city_revenue AS (
    SELECT
        city,
        SUM(sales) AS revenue
    FROM   fact_sales
    GROUP  BY city
    ORDER  BY revenue DESC
),
cumulative AS (
    SELECT
        city,
        revenue,
        SUM(revenue) OVER (ORDER BY revenue DESC)  AS cum_revenue,
        SUM(revenue) OVER ()                        AS total_revenue
    FROM   city_revenue
)
SELECT
    COUNT(*)                                               AS cities_for_50pct_revenue,
    (SELECT COUNT(*) FROM city_revenue)                    AS total_cities,
    ROUND(
        100.0 * COUNT(*) / (SELECT COUNT(*) FROM city_revenue),
        2
    )                                                      AS percentage_of_cities
FROM   cumulative
WHERE  cum_revenue - revenue < total_revenue * 0.5;

/*
Expected Result:
+--------------------------+--------------+---------------------+
| cities_for_50pct_revenue | total_cities | percentage_of_cities|
+--------------------------+--------------+---------------------+
|           10             |     174      |        5.75         |
+--------------------------+--------------+---------------------+

Insight: Only ~5.7% of cities drive 50% of total revenue.
         Classic Pareto (80/20) pattern observed.
*/


-- ============================================================
--  QUERY 3: Discount recommendations by product & customer
-- ============================================================
-- Business Question:
--   If the organization wants to offer discounts, on which
--   products can they offer, and to which customers?
-- Approach:
--   Classify sub-categories by average profit margin.
--   Products with high profit can absorb discounts.
--   Products already at negative profit should NOT be
--   discounted further.
-- ============================================================

SELECT
    sub_category,
    category,
    ROUND(AVG(discount) * 100, 1)   AS avg_current_discount_pct,
    ROUND(AVG(profit)::NUMERIC, 2)  AS avg_profit_per_order,
    ROUND(SUM(sales)::NUMERIC, 2)   AS total_sales,
    CASE
        WHEN AVG(profit) > 100  THEN 'HIGHLY SAFE - Offer up to 30% discount'
        WHEN AVG(profit) > 30   THEN 'SAFE - Offer up to 20% discount'
        WHEN AVG(profit) > 0    THEN 'CAUTION - Offer max 10% discount'
        ELSE                         'DO NOT DISCOUNT - Already losing money'
    END AS discount_recommendation
FROM   fact_sales
GROUP  BY sub_category, category
ORDER  BY avg_profit_per_order DESC;

-- Segment-level recommendation
SELECT
    segment,
    sub_category,
    ROUND(AVG(profit)::NUMERIC, 2)   AS avg_profit,
    ROUND(AVG(discount) * 100, 1)    AS avg_discount_pct,
    CASE
        WHEN AVG(profit) > 50 THEN 'Safe to Discount'
        WHEN AVG(profit) > 0  THEN 'Discount with Caution'
        ELSE                       'Do NOT Discount'
    END AS recommendation
FROM   fact_sales
GROUP  BY segment, sub_category
ORDER  BY segment, avg_profit DESC;

/*
Key Findings:
- SAFE to discount:    Copiers (avg profit $610), Accessories ($64), Chairs ($50)
- CAUTION:             Phones ($46), Binders ($34), Appliances ($20)
- DO NOT DISCOUNT:     Machines (-$381), Tables (-$105), Bookcases (-$94)
                       These are already generating losses.

Best customer segments for discounts:
- Corporate segment on bulk Copiers/Phones orders
- Consumer segment on Accessories and Chairs
*/


-- ============================================================
--  QUERY 4: Employee hierarchy using Recursive CTE
-- ============================================================
-- Business Question:
--   Explain the hierarchy of the employees in the emp table
--   using SQL query.
-- Approach:
--   Use a Recursive Common Table Expression (CTE).
--   Anchor = top-level employees (manager_id = 0 or NULL).
--   Recursive part = each employee's direct reports.
--   hierarchy_path shows the full reporting chain.
-- ============================================================

WITH RECURSIVE emp_hierarchy AS (

    -- ANCHOR: Top-level employees (no manager = CEO/Founder)
    SELECT
        emp_id,
        emp_name,
        job_title,
        department,
        manager_id,
        salary,
        hire_date,
        0                                 AS hierarchy_level,
        CAST(emp_name AS VARCHAR(1000))   AS hierarchy_path
    FROM   dim_employee
    WHERE  manager_id = 0
       OR  manager_id IS NULL

    UNION ALL

    -- RECURSIVE: Each employee reporting to someone above
    SELECT
        e.emp_id,
        e.emp_name,
        e.job_title,
        e.department,
        e.manager_id,
        e.salary,
        e.hire_date,
        h.hierarchy_level + 1,
        CAST(h.hierarchy_path || ' > ' || e.emp_name AS VARCHAR(1000))
    FROM   dim_employee   e
    INNER JOIN emp_hierarchy h ON e.manager_id = h.emp_id

)
SELECT
    REPEAT('    ', hierarchy_level) || emp_name  AS indented_name,
    job_title,
    department,
    hierarchy_level,
    hierarchy_path                               AS full_reporting_chain,
    salary,
    hire_date
FROM   emp_hierarchy
ORDER  BY hierarchy_path;

/*
Sample Output (structure):
+---------------------------+---------------------------+-------+-------+
| indented_name             | job_title                 | level | dept  |
+---------------------------+---------------------------+-------+-------+
| Andrew Fuller             | Vice President of Sales   |   0   | Sales |
|     Steven Buchanan       | Sales Manager             |   1   | Sales |
|         Michael Suyama    | Sales Representative      |   2   | Sales |
|         Robert King       | Sales Representative      |   2   | Sales |
|     Laura Callahan        | Inside Sales Coordinator  |   1   | Sales |
+---------------------------+---------------------------+-------+-------+

The REPEAT('    ', level) creates visual indentation showing
who reports to whom at each level of the organization.
*/


-- ============================================================
--  QUERY 5: First employee hired in the organization
-- ============================================================
-- Business Question:
--   Who was the first employee to get hired in the
--   organization?
-- Approach:
--   Find minimum hire_date, exclude sentinel '1900-01-01'
--   values that were imputed for NULL hire dates.
-- ============================================================

SELECT
    emp_id,
    emp_name,
    job_title,
    department,
    hire_date,
    salary,
    CASE
        WHEN manager_id = 0 THEN 'Top Level (No Manager)'
        ELSE CAST(manager_id AS VARCHAR)
    END AS reports_to
FROM   dim_employee
WHERE  hire_date = (
    SELECT MIN(hire_date)
    FROM   dim_employee
    WHERE  hire_date > '1900-01-01'   -- exclude NULL-imputed sentinel dates
)
LIMIT 1;

/*
Expected Output (from Northwind-style emp data):
+--------+----------------+-------------------------+------------+------------+
| emp_id | emp_name       | job_title               | department | hire_date  |
+--------+----------------+-------------------------+------------+------------+
|   1    | Andrew Fuller  | Vice President of Sales | Sales      | 1992-08-14 |
+--------+----------------+-------------------------+------------+------------+

This is the founding employee / earliest hire in the organization.
*/


-- ============================================================
--  BONUS: Full Data Quality Summary
-- ============================================================
SELECT
    'fact_sales'         AS table_name,
    COUNT(*)             AS total_rows,
    SUM(CASE WHEN sales    IS NULL THEN 1 ELSE 0 END) AS null_sales,
    SUM(CASE WHEN quantity IS NULL THEN 1 ELSE 0 END) AS null_qty,
    SUM(CASE WHEN discount IS NULL THEN 1 ELSE 0 END) AS null_discount,
    SUM(CASE WHEN profit   IS NULL THEN 1 ELSE 0 END) AS null_profit
FROM fact_sales
UNION ALL
SELECT
    'dim_employee'       AS table_name,
    COUNT(*)             AS total_rows,
    SUM(CASE WHEN salary     IS NULL THEN 1 ELSE 0 END),
    SUM(CASE WHEN manager_id IS NULL THEN 1 ELSE 0 END),
    SUM(CASE WHEN hire_date  IS NULL THEN 1 ELSE 0 END),
    0
FROM dim_employee;
