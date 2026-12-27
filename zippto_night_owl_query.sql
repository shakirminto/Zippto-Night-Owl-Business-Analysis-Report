/*
===============================================================================
ZIPPTO NIGHT OWL - MYSQL WORKBENCH PROJECT SCRIPT
the queries i used while making projects

Note - My PowerBI Live Dashboard link is not working. I have uploaded my dashboard to my github file. Please look the dashboard from there. Please Accept my project.

-- Creating Database
Create database zippto_night_owl;
-- Importing all the Tables with the help of Python Script Using Library
( import pandas as pd  import mysql.connector  import os)



USE zippto_night_owl;


/* ============================================================================
   01. SOURCE TABLE INSPECTION AND IMPORT VALIDATION
   ============================================================================ */

SELECT * FROM orders LIMIT 10;

DESCRIBE orders;
DESCRIBE customers;
DESCRIBE riders;
DESCRIBE stores;
DESCRIBE experiment_assignment;
DESCRIBE cost_rider_by_hour;

-- Check the imported record counts.
SELECT 'orders' AS table_name, COUNT(*) AS total_rows FROM orders
UNION ALL
SELECT 'customers', COUNT(*) FROM customers
UNION ALL
SELECT 'riders', COUNT(*) FROM riders
UNION ALL
SELECT 'stores', COUNT(*) FROM stores
UNION ALL
SELECT 'experiment_assignment', COUNT(*) FROM experiment_assignment
UNION ALL
SELECT 'cost_rider_by_hour', COUNT(*) FROM cost_rider_by_hour;

-- Check order status distribution.
SELECT status, COUNT(*) AS total_records
FROM orders
GROUP BY status
ORDER BY total_records DESC;

-- Check duplicate order IDs.
SELECT order_id, COUNT(*) AS occurrence_count
FROM orders
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY occurrence_count DESC;

-- Total duplicate rows beyond the first occurrence per order_id.
SELECT COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows
FROM orders;

-- Check city variations.
SELECT city, COUNT(*) AS total_records
FROM orders
GROUP BY city
ORDER BY city;

-- Check source-system distribution.
SELECT source_system, COUNT(*) AS total_records
FROM orders
GROUP BY source_system;

-- Check test orders.
SELECT is_test, COUNT(*) AS total_records
FROM orders
GROUP BY is_test;

-- Check refund records.
SELECT status, COUNT(*) AS total_records, SUM(gmv) AS total_gmv
FROM orders
WHERE UPPER(TRIM(status)) = 'REFUNDED'
GROUP BY status;

-- Check missing values.
SELECT
    SUM(order_id IS NULL) AS missing_order_id,
    SUM(customer_id IS NULL) AS missing_customer_id,
    SUM(store_id IS NULL) AS missing_store_id,
    SUM(rider_id IS NULL) AS missing_rider_id,
    SUM(city IS NULL) AS missing_city,
    SUM(created_at IS NULL) AS missing_created_at,
    SUM(gmv IS NULL) AS missing_gmv,
    SUM(discount IS NULL) AS missing_discount,
    SUM(delivery_fee IS NULL) AS missing_delivery_fee
FROM orders;

-- Count raw UTC timestamps (Z suffix).
SELECT COUNT(*) AS total_utc_rows
FROM orders
WHERE RIGHT(TRIM(created_at), 1) = 'Z';


/* ============================================================================
   02. DATA PREPARATION
   ============================================================================ */

-- Step 1: Preserve a backup of the original imported orders table.
DROP TABLE IF EXISTS orders_backup;
CREATE TABLE orders_backup AS
SELECT * FROM orders;

-- Step 2: Remove duplicate order records.
-- Prefer app records over legacy_pos records; then use created_at as tie-breaker.
DROP TABLE IF EXISTS orders_deduplicated;

CREATE TABLE orders_deduplicated AS
WITH ranked_orders AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY
                CASE WHEN LOWER(TRIM(source_system)) = 'app' THEN 1 ELSE 2 END,
                created_at
        ) AS row_num
    FROM orders
)
SELECT
    order_id, customer_id, store_id, rider_id, city, created_at,
    source_system, status, gmv, discount, delivery_fee, promo_code,
    promised_minutes, delivered_minutes, is_test
FROM ranked_orders
WHERE row_num = 1;

SELECT COUNT(*) AS total_rows,
       COUNT(DISTINCT order_id) AS unique_orders
FROM orders_deduplicated;

-- Step 3: Standardise city names.
DROP TABLE IF EXISTS orders_city_clean;

CREATE TABLE orders_city_clean AS
SELECT
    order_id, customer_id, store_id, rider_id,
    CASE
        WHEN LOWER(TRIM(city)) IN ('bengaluru','bangalore','blr') THEN 'Bengaluru'
        WHEN LOWER(TRIM(city)) IN ('mumbai','bombay') THEN 'Mumbai'
        WHEN LOWER(TRIM(city)) IN ('gurugram','gurgaon') THEN 'Gurugram'
        WHEN LOWER(TRIM(city)) IN ('hyderabad','hyd') THEN 'Hyderabad'
        ELSE 'Unknown'
    END AS city,
    created_at, source_system, status, gmv, discount, delivery_fee,
    promo_code, promised_minutes, delivered_minutes, is_test
FROM orders_deduplicated;

-- Validate city standardisation.
SELECT city, COUNT(*) AS total_orders
FROM orders_city_clean
GROUP BY city
ORDER BY city;

-- Step 4: Convert UTC timestamps into IST.
-- The source draft uses legacy_pos for UTC values and app for IST values.
-- Explicit offsets avoid dependence on MySQL timezone-name tables.
DROP TABLE IF EXISTS orders_timestamp_clean;

CREATE TABLE orders_timestamp_clean AS
SELECT
    order_id, customer_id, store_id, rider_id, city,
    CASE
        WHEN LOWER(TRIM(source_system)) = 'legacy_pos'
             AND RIGHT(TRIM(created_at), 1) = 'Z'
        THEN TIMESTAMPADD(
                 MINUTE, 330,
                 STR_TO_DATE(
                     REPLACE(REPLACE(TRIM(created_at), 'T', ' '), 'Z', ''),
                     '%Y-%m-%d %H:%i:%s'
                 )
             )
        WHEN LOWER(TRIM(source_system)) = 'app'
        THEN STR_TO_DATE(
                 REPLACE(TRIM(created_at), 'T', ' '),
                 '%Y-%m-%d %H:%i:%s'
             )
        ELSE STR_TO_DATE(
                 REPLACE(REPLACE(TRIM(created_at), 'T', ' '), 'Z', ''),
                 '%Y-%m-%d %H:%i:%s'
             )
    END AS created_at_ist,
    source_system, status, gmv, discount, delivery_fee, promo_code,
    promised_minutes, delivered_minutes, is_test
FROM orders_city_clean;

-- Check failed timestamp conversions by source system.
SELECT
    source_system,
    COUNT(*) AS total_rows,
    SUM(created_at_ist IS NULL) AS failed_conversions
FROM orders_timestamp_clean
GROUP BY source_system;

-- Step 5: Remove test orders.
DROP TABLE IF EXISTS orders_final_clean;

CREATE TABLE orders_final_clean AS
SELECT *
FROM orders_timestamp_clean
WHERE NOT (
    LOWER(TRIM(CAST(is_test AS CHAR))) IN ('true','1','yes')
);

-- Validate that no test orders remain.
SELECT
    COUNT(*) AS total_rows,
    SUM(LOWER(TRIM(CAST(is_test AS CHAR))) IN ('true','1','yes'))
        AS remaining_test_orders
FROM orders_final_clean;

-- Step 6A: Keep delivered orders as the analysis population.
DROP TABLE IF EXISTS delivered_orders;

CREATE TABLE delivered_orders AS
SELECT *
FROM orders_final_clean
WHERE UPPER(TRIM(status)) = 'DELIVERED';

-- Step 6B: Keep refund records separately and link them to the original order.
DROP TABLE IF EXISTS refunds_clean;

CREATE TABLE refunds_clean AS
SELECT
    order_id AS refund_id,
    CASE
        WHEN RIGHT(order_id, 2) = '-R'
        THEN LEFT(order_id, CHAR_LENGTH(order_id) - 2)
        ELSE order_id
    END AS original_order_id,
    customer_id, store_id, city, created_at_ist,
    CAST(gmv AS DECIMAL(12,2)) AS refund_gmv
FROM orders_final_clean
WHERE UPPER(TRIM(status)) = 'REFUNDED';

DROP TABLE IF EXISTS refund_summary;

CREATE TABLE refund_summary AS
SELECT original_order_id, SUM(refund_gmv) AS total_refund_gmv
FROM refunds_clean
GROUP BY original_order_id;

-- Step 7: Cost assumptions.
DROP TABLE IF EXISTS cost_assumptions;

CREATE TABLE cost_assumptions (
    gross_margin DECIMAL(6,4) NOT NULL,
    packaging_cost DECIMAL(10,2) NOT NULL,
    night_store_cost DECIMAL(10,2) NOT NULL
);

INSERT INTO cost_assumptions (gross_margin, packaging_cost, night_store_cost)
VALUES (0.22, 7.00, 2300.00);

SELECT * FROM cost_assumptions;


/* ============================================================================
   03. FINAL ANALYTICAL TABLE: final_orders
   ============================================================================ */

DROP TABLE IF EXISTS final_orders;

CREATE TABLE final_orders AS
SELECT
    o.order_id,
    o.customer_id,
    o.store_id,
    o.rider_id,
    o.city,
    o.created_at_ist,
    DATE(o.created_at_ist) AS order_date,
    o.source_system,
    UPPER(TRIM(o.status)) AS status,
    CAST(o.gmv AS DECIMAL(12,2)) AS gmv,
    CAST(o.discount AS DECIMAL(12,2)) AS discount,
    CAST(o.delivery_fee AS DECIMAL(12,2)) AS delivery_fee,
    COALESCE(r.total_refund_gmv, 0.00) AS refund_gmv,
    CAST(o.gmv AS DECIMAL(12,2)) + COALESCE(r.total_refund_gmv, 0.00) AS net_gmv,
    CAST(o.promised_minutes AS SIGNED) AS promised_minutes,
    CAST(o.delivered_minutes AS DECIMAL(10,2)) AS delivered_minutes,
    HOUR(o.created_at_ist) AS order_hour,
    CASE
        WHEN HOUR(o.created_at_ist) BETWEEN 0 AND 3 THEN 'Night'
        ELSE 'Day'
    END AS hour_category,
    CASE
        WHEN HOUR(o.created_at_ist) BETWEEN 0 AND 3 THEN '00-03'
        WHEN HOUR(o.created_at_ist) BETWEEN 4 AND 5 THEN '04-05'
        WHEN HOUR(o.created_at_ist) BETWEEN 6 AND 21 THEN '06-21'
        ELSE '22-23'
    END AS hour_band,
    c.gross_margin,
    c.packaging_cost,
    cr.rider_cost_per_order,
    /* Revenue includes the linked refund amount before applying gross margin. */
    (c.gross_margin *
        (CAST(o.gmv AS DECIMAL(12,2))
         + COALESCE(r.total_refund_gmv, 0.00)
         - CAST(o.discount AS DECIMAL(12,2)))
     + CAST(o.delivery_fee AS DECIMAL(12,2))) AS net_revenue,
    (c.gross_margin *
        (CAST(o.gmv AS DECIMAL(12,2))
         + COALESCE(r.total_refund_gmv, 0.00)
         - CAST(o.discount AS DECIMAL(12,2)))
     + CAST(o.delivery_fee AS DECIMAL(12,2))
     - cr.rider_cost_per_order
     - c.packaging_cost) AS contribution_before_store_cost
FROM delivered_orders o
CROSS JOIN cost_assumptions c
LEFT JOIN refund_summary r
       ON o.order_id = r.original_order_id
LEFT JOIN cost_rider_by_hour cr
       ON HOUR(o.created_at_ist) = cr.hour;

ALTER TABLE final_orders
    ADD PRIMARY KEY (order_id),
    ADD INDEX idx_final_created (created_at_ist),
    ADD INDEX idx_final_city_hour (city, hour_category),
    ADD INDEX idx_final_customer (customer_id),
    ADD INDEX idx_final_store_date (store_id, order_date);

-- Validate the final analytical dataset.
SELECT
    COUNT(*) AS final_order_rows,
    COUNT(DISTINCT order_id) AS unique_order_ids,
    COUNT(*) - COUNT(DISTINCT order_id) AS remaining_duplicates,
    SUM(created_at_ist IS NULL) AS missing_ist_timestamps,
    SUM(rider_cost_per_order IS NULL) AS missing_rider_costs
FROM final_orders;

SELECT hour_category, COUNT(*) AS total_orders
FROM final_orders
GROUP BY hour_category;

SELECT city, COUNT(*) AS total_orders
FROM final_orders
GROUP BY city
ORDER BY total_orders DESC;

-- Reconcile each data preparation stage.
SELECT 'Raw Orders' AS stage, COUNT(*) AS total_rows FROM orders
UNION ALL
SELECT 'Deduplicated Orders', COUNT(*) FROM orders_deduplicated
UNION ALL
SELECT 'City Cleaned', COUNT(*) FROM orders_city_clean
UNION ALL
SELECT 'Timestamp Cleaned', COUNT(*) FROM orders_timestamp_clean
UNION ALL
SELECT 'Final Cleaned Orders', COUNT(*) FROM orders_final_clean
UNION ALL
SELECT 'Delivered Orders', COUNT(*) FROM delivered_orders
UNION ALL
SELECT 'Refund Records', COUNT(*) FROM refunds_clean
UNION ALL
SELECT 'Final Analytical Orders', COUNT(*) FROM final_orders;


/* ============================================================================
   04. Q1-Q5: BUSINESS QUESTIONS
   ============================================================================ */

-- Q1. How many delivered orders are there after cleaning (all 16 weeks)?
-- Business objective: Calculate delivered order volume after removing duplicates
-- and test records.
SELECT COUNT(*) AS total_delivered_orders
FROM final_orders;

-- Q2. Net GMV by city since launch, ranked.
-- Business objective: Identify which city generates the highest net GMV.
SELECT
    city,
    ROUND(SUM(gmv), 2) AS total_gmv,
    ROUND(-SUM(refund_gmv), 2) AS refunded_gmv_positive,
    ROUND(SUM(net_gmv), 2) AS net_gmv,
    RANK() OVER (ORDER BY SUM(net_gmv) DESC) AS city_rank
FROM final_orders
WHERE created_at_ist >= '2026-09-28 00:00:00'
GROUP BY city
ORDER BY net_gmv DESC;

-- Q3. What percentage of orders since launch are night orders?
-- Night = 00:00-03:59 IST.
SELECT
    COUNT(*) AS total_orders,
    SUM(hour_category = 'Night') AS night_orders,
    SUM(hour_category = 'Day') AS day_orders,
    ROUND(100.0 * SUM(hour_category = 'Night') / NULLIF(COUNT(*),0), 2)
        AS night_order_percentage
FROM final_orders
WHERE created_at_ist >= '2026-09-28 00:00:00';

-- Q4. Average order value of night and day orders.
-- Returns both gross GMV AOV and net-GMV AOV.
-- Net-GMV AOV is the confirmed Night AOV KPI basis used in the final report.
SELECT
    hour_category,
    COUNT(*) AS total_orders,
    ROUND(SUM(gmv), 2) AS total_gmv,
    ROUND(AVG(gmv), 2) AS gross_gmv_average_order_value,
    ROUND(SUM(net_gmv), 2) AS total_net_gmv,
    ROUND(SUM(net_gmv) / NULLIF(COUNT(*),0), 2) AS net_gmv_average_order_value
FROM final_orders
WHERE created_at_ist >= '2026-09-28 00:00:00'
GROUP BY hour_category
ORDER BY CASE WHEN hour_category = 'Night' THEN 1 ELSE 2 END;

-- Q5. On-time delivery percentage for night and day.
-- Orders with missing promised/delivered minutes are excluded from the denominator.
SELECT
    hour_category,
    COUNT(*) AS total_orders,
    SUM(delivered_minutes IS NOT NULL AND promised_minutes IS NOT NULL)
        AS valid_delivery_orders,
    SUM(delivered_minutes IS NOT NULL
        AND promised_minutes IS NOT NULL
        AND delivered_minutes <= promised_minutes) AS on_time_orders,
    ROUND(
        100.0 * SUM(delivered_minutes IS NOT NULL
                    AND promised_minutes IS NOT NULL
                    AND delivered_minutes <= promised_minutes)
        / NULLIF(SUM(delivered_minutes IS NOT NULL
                     AND promised_minutes IS NOT NULL), 0),
        2
    ) AS on_time_percentage
FROM final_orders
WHERE created_at_ist >= '2026-09-28 00:00:00'
GROUP BY hour_category;


/* ============================================================================
   05. Q6-Q7: CONTRIBUTION MARGIN AND STORE COST
   ============================================================================ */

-- Create every calendar night from launch through the last order date.
-- This counts every night-enabled store-night, including store-nights with
-- zero orders.
DROP TABLE IF EXISTS calendar_nights;

CREATE TABLE calendar_nights AS
WITH RECURSIVE dates AS (
    SELECT DATE('2026-09-28') AS night_date
    UNION ALL
    SELECT DATE_ADD(night_date, INTERVAL 1 DAY)
    FROM dates
    WHERE night_date < (
        SELECT MAX(DATE(created_at_ist))
        FROM final_orders
        WHERE created_at_ist >= '2026-09-28 00:00:00'
    )
)
SELECT night_date FROM dates;

-- Calculate fixed night-store cost by city.
DROP TABLE IF EXISTS night_store_cost_by_city;

CREATE TABLE night_store_cost_by_city AS
SELECT
    CASE
        WHEN LOWER(TRIM(s.city)) IN ('bengaluru','bangalore','blr') THEN 'Bengaluru'
        WHEN LOWER(TRIM(s.city)) IN ('mumbai','bombay') THEN 'Mumbai'
        WHEN LOWER(TRIM(s.city)) IN ('gurugram','gurgaon') THEN 'Gurugram'
        WHEN LOWER(TRIM(s.city)) IN ('hyderabad','hyd') THEN 'Hyderabad'
        ELSE 'Unknown'
    END AS city,
    COUNT(*) AS enabled_store_nights,
    COUNT(*) * (SELECT night_store_cost FROM cost_assumptions)
        AS total_night_store_cost
FROM stores s
CROSS JOIN calendar_nights n
WHERE LOWER(TRIM(CAST(s.night_enabled AS CHAR))) IN ('true','1','yes')
GROUP BY
    CASE
        WHEN LOWER(TRIM(s.city)) IN ('bengaluru','bangalore','blr') THEN 'Bengaluru'
        WHEN LOWER(TRIM(s.city)) IN ('mumbai','bombay') THEN 'Mumbai'
        WHEN LOWER(TRIM(s.city)) IN ('gurugram','gurgaon') THEN 'Gurugram'
        WHEN LOWER(TRIM(s.city)) IN ('hyderabad','hyd') THEN 'Hyderabad'
        ELSE 'Unknown'
    END;

SELECT * FROM night_store_cost_by_city;

-- Q6. Contribution margin per order for night and day.
-- Night fixed store costs are deducted from the night group only.
WITH margin_summary AS (
    SELECT
        hour_category,
        COUNT(*) AS total_orders,
        SUM(net_revenue) AS total_net_revenue,
        SUM(rider_cost_per_order) AS total_rider_cost,
        SUM(packaging_cost) AS total_packaging_cost,
        SUM(contribution_before_store_cost) AS contribution_before_store_cost
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
    GROUP BY hour_category
),
night_cost AS (
    SELECT COALESCE(SUM(total_night_store_cost),0) AS total_night_store_cost
    FROM night_store_cost_by_city
)
SELECT
    m.hour_category,
    m.total_orders,
    ROUND(m.total_net_revenue, 2) AS net_revenue,
    ROUND(m.total_rider_cost, 2) AS rider_cost,
    ROUND(m.total_packaging_cost, 2) AS packaging_cost,
    ROUND(CASE WHEN m.hour_category = 'Night'
               THEN n.total_night_store_cost ELSE 0 END, 2) AS night_store_cost,
    ROUND(m.contribution_before_store_cost
          - CASE WHEN m.hour_category = 'Night'
                 THEN n.total_night_store_cost ELSE 0 END, 2)
        AS total_contribution_margin,
    ROUND((m.contribution_before_store_cost
          - CASE WHEN m.hour_category = 'Night'
                 THEN n.total_night_store_cost ELSE 0 END)
          / NULLIF(m.total_orders,0), 2) AS contribution_margin_per_order
FROM margin_summary m
CROSS JOIN night_cost n;

-- Q7. Which city has the most negative contribution margin per night order?
-- Allocate each city's fixed cost over its night orders.
WITH city_margin AS (
    SELECT
        city,
        COUNT(*) AS night_orders,
        SUM(contribution_before_store_cost) AS contribution_before_store_cost
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND hour_category = 'Night'
    GROUP BY city
)
SELECT
    m.city,
    m.night_orders,
    COALESCE(s.total_night_store_cost,0) AS night_store_cost,
    ROUND(
        (m.contribution_before_store_cost
         - COALESCE(s.total_night_store_cost,0))
        / NULLIF(m.night_orders,0),
        2
    ) AS contribution_margin_per_night_order
FROM city_margin m
LEFT JOIN night_store_cost_by_city s ON m.city = s.city
ORDER BY contribution_margin_per_night_order ASC
LIMIT 1;


/* ============================================================================
   06. Q8-Q12: CUSTOMER BEHAVIOUR, REFUNDS AND EXPERIMENT
   ============================================================================ */

-- Q8. What is the night repeat rate?
-- A repeat customer has at least two night orders since launch.
WITH customer_night_orders AS (
    SELECT customer_id, COUNT(*) AS night_orders
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND hour_category = 'Night'
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS total_night_customers,
    SUM(night_orders >= 2) AS repeat_customers,
    ROUND(100.0 * SUM(night_orders >= 2) / NULLIF(COUNT(*),0), 2)
        AS night_repeat_rate_percentage
FROM customer_night_orders;

-- Q9. What is the refund rate for night and day orders?
SELECT
    hour_category,
    ROUND(SUM(gmv), 2) AS total_gmv,
    ROUND(-SUM(refund_gmv), 2) AS refunded_gmv_positive,
    ROUND(100.0 * -SUM(refund_gmv) / NULLIF(SUM(gmv),0), 2)
        AS refund_rate_percentage
FROM final_orders
WHERE created_at_ist >= '2026-09-28 00:00:00'
GROUP BY hour_category
ORDER BY hour_category;

-- Q10. How many duplicate order rows were removed?
SELECT
    (SELECT COUNT(*) FROM orders) AS raw_rows,
    (SELECT COUNT(*) FROM orders_deduplicated) AS rows_after_deduplication,
    (SELECT COUNT(*) FROM orders)
      - (SELECT COUNT(*) FROM orders_deduplicated) AS duplicate_rows_removed;

-- Q11. How many raw rows have timestamps in UTC?
SELECT COUNT(*) AS total_utc_rows
FROM orders
WHERE RIGHT(TRIM(created_at),1) = 'Z';

-- Q12. Night orders per assigned user in free-delivery and control groups.
-- Include assigned users with zero night orders in the denominator.
WITH customer_night_orders AS (
    SELECT customer_id, COUNT(*) AS night_orders
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND hour_category = 'Night'
    GROUP BY customer_id
),
group_results AS (
    SELECT
        e.experiment_group,
        COUNT(*) AS assigned_users,
        SUM(COALESCE(n.night_orders,0)) AS total_night_orders
    FROM experiment_assignment e
    LEFT JOIN customer_night_orders n
           ON e.customer_id = n.customer_id
    GROUP BY e.experiment_group
),
rates AS (
    SELECT
        experiment_group,
        assigned_users,
        total_night_orders,
        total_night_orders / NULLIF(assigned_users,0) AS orders_per_assigned_user
    FROM group_results
)
SELECT
    f.assigned_users AS free_delivery_users,
    f.total_night_orders AS free_delivery_orders,
    ROUND(f.orders_per_assigned_user,4) AS free_delivery_orders_per_user,
    c.assigned_users AS control_users,
    c.total_night_orders AS control_orders,
    ROUND(c.orders_per_assigned_user,4) AS control_orders_per_user,
    ROUND(
        100.0 * (f.orders_per_assigned_user - c.orders_per_assigned_user)
        / NULLIF(c.orders_per_assigned_user,0),
        2
    ) AS percentage_lift
FROM rates f
CROSS JOIN rates c
WHERE LOWER(f.experiment_group) = 'free_delivery'
  AND LOWER(c.experiment_group) = 'control';


/* ============================================================================
   07. M2: CONTRIBUTION MARGIN BY CITY AND HOUR BAND
   ============================================================================ */

WITH city_hour_margin AS (
    SELECT
        city,
        hour_band,
        COUNT(*) AS total_orders,
        SUM(net_revenue) AS net_revenue,
        SUM(rider_cost_per_order) AS rider_cost,
        SUM(packaging_cost) AS packaging_cost,
        SUM(contribution_before_store_cost) AS contribution_before_store_cost
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
    GROUP BY city, hour_band
)
SELECT
    h.city,
    h.hour_band,
    h.total_orders,
    ROUND(h.net_revenue,2) AS net_revenue,
    ROUND(h.rider_cost,2) AS rider_cost,
    ROUND(h.packaging_cost,2) AS packaging_cost,
    ROUND(
        CASE WHEN h.hour_band = '00-03'
             THEN COALESCE(s.total_night_store_cost,0) ELSE 0 END, 2
    ) AS night_store_cost,
    ROUND(
        (h.contribution_before_store_cost
         - CASE WHEN h.hour_band = '00-03'
                THEN COALESCE(s.total_night_store_cost,0) ELSE 0 END)
        / NULLIF(h.total_orders,0),
        2
    ) AS contribution_margin_per_order
FROM city_hour_margin h
LEFT JOIN night_store_cost_by_city s ON h.city = s.city
ORDER BY h.city, FIELD(h.hour_band,'00-03','04-05','06-21','22-23');


/* ============================================================================
   08. M4: EXPERIMENT ANALYSIS
   ============================================================================ */

-- A. Randomisation check: assigned users by experiment group and city.
SELECT
    e.experiment_group,
    c.city,
    COUNT(*) AS assigned_users
FROM experiment_assignment e
LEFT JOIN customers c ON e.customer_id = c.customer_id
GROUP BY e.experiment_group, c.city
ORDER BY c.city, e.experiment_group;

SELECT experiment_group, COUNT(*) AS assigned_users
FROM experiment_assignment
GROUP BY experiment_group;

-- B. Conversion rate by experiment group.
-- Conversion = assigned customers with at least one night order / all assigned customers.
WITH customer_orders AS (
    SELECT customer_id, COUNT(*) AS night_orders
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND hour_category = 'Night'
    GROUP BY customer_id
)
SELECT
    e.experiment_group,
    COUNT(*) AS assigned_users,
    SUM(COALESCE(o.night_orders,0) >= 1) AS converted_users,
    ROUND(100.0 * SUM(COALESCE(o.night_orders,0) >= 1)
          / NULLIF(COUNT(*),0),2) AS conversion_percentage
FROM experiment_assignment e
LEFT JOIN customer_orders o ON e.customer_id = o.customer_id
GROUP BY e.experiment_group;

-- C. AOV by experiment group.
-- This is order-level AOV among customers' observed night orders.
SELECT
    e.experiment_group,
    COUNT(o.order_id) AS total_night_orders,
    ROUND(AVG(o.gmv),2) AS average_order_value,
    ROUND(AVG(o.delivery_fee),2) AS average_delivery_fee
FROM experiment_assignment e
LEFT JOIN final_orders o
       ON e.customer_id = o.customer_id
      AND o.created_at_ist >= '2026-09-28 00:00:00'
      AND o.hour_category = 'Night'
GROUP BY e.experiment_group;

-- D. Variable contribution by experiment group.
-- Fixed store costs are excluded here because this is a comparison between
-- randomised user groups; fixed costs are handled in overall profitability.
SELECT
    e.experiment_group,
    COUNT(o.order_id) AS night_orders,
    ROUND(SUM(o.net_revenue),2) AS net_revenue,
    ROUND(SUM(o.rider_cost_per_order),2) AS rider_cost,
    ROUND(SUM(o.packaging_cost),2) AS packaging_cost,
    ROUND(SUM(o.contribution_before_store_cost),2) AS total_variable_contribution,
    ROUND(AVG(o.contribution_before_store_cost),2) AS variable_contribution_per_order,
    ROUND(
        SUM(o.contribution_before_store_cost)
        / NULLIF(COUNT(DISTINCT e.customer_id),0),2
    ) AS variable_contribution_per_assigned_user
FROM experiment_assignment e
LEFT JOIN final_orders o
       ON e.customer_id = o.customer_id
      AND o.created_at_ist >= '2026-09-28 00:00:00'
      AND o.hour_category = 'Night'
GROUP BY e.experiment_group;

-- E. Statistical significance and 95% confidence interval for
-- night orders per assigned user. Zero-order users are included.
WITH customer_orders AS (
    SELECT customer_id, COUNT(*) AS night_orders
    FROM final_orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND hour_category = 'Night'
    GROUP BY customer_id
),
user_level AS (
    SELECT
        e.customer_id,
        LOWER(e.experiment_group) AS experiment_group,
        COALESCE(o.night_orders,0) AS night_orders
    FROM experiment_assignment e
    LEFT JOIN customer_orders o ON e.customer_id = o.customer_id
),
group_stats AS (
    SELECT
        experiment_group,
        COUNT(*) AS n,
        AVG(night_orders) AS mean_orders,
        VAR_SAMP(night_orders) AS variance_orders
    FROM user_level
    GROUP BY experiment_group
),
comparison AS (
    SELECT
        f.n AS free_users,
        c.n AS control_users,
        f.mean_orders AS free_mean,
        c.mean_orders AS control_mean,
        SQRT(f.variance_orders / f.n + c.variance_orders / c.n) AS standard_error
    FROM group_stats f
    CROSS JOIN group_stats c
    WHERE f.experiment_group = 'free_delivery'
      AND c.experiment_group = 'control'
)
SELECT
    free_users,
    control_users,
    ROUND(free_mean,5) AS free_orders_per_user,
    ROUND(control_mean,5) AS control_orders_per_user,
    ROUND(free_mean-control_mean,5) AS difference_in_means,
    ROUND(free_mean-control_mean-1.96*standard_error,5) AS ci_lower_95,
    ROUND(free_mean-control_mean+1.96*standard_error,5) AS ci_upper_95,
    ROUND((free_mean-control_mean)/NULLIF(standard_error,0),4) AS z_score,
    CASE
        WHEN ABS((free_mean-control_mean)/NULLIF(standard_error,0)) >= 1.96
        THEN 'Statistically significant at approx. 5% level'
        ELSE 'Not statistically significant at approx. 5% level'
    END AS significance_result
FROM comparison;

-- F. Weekly novelty-effect analysis.
-- Eight consecutive 7-day periods starting on launch date.
-- Each week's denominator includes every assigned user, including zero orders.
WITH RECURSIVE weeks AS (
    SELECT 1 AS week_number, DATE('2026-09-28') AS week_start
    UNION ALL
    SELECT week_number + 1, DATE_ADD(week_start, INTERVAL 7 DAY)
    FROM weeks
    WHERE week_number < 8
),
weekly_orders AS (
    SELECT
        e.experiment_group,
        w.week_number,
        w.week_start,
        COUNT(DISTINCT e.customer_id) AS assigned_users,
        COUNT(o.order_id) AS night_orders
    FROM weeks w
    CROSS JOIN experiment_assignment e
    LEFT JOIN final_orders o
           ON e.customer_id = o.customer_id
          AND o.created_at_ist >= w.week_start
          AND o.created_at_ist < DATE_ADD(w.week_start, INTERVAL 7 DAY)
          AND o.hour_category = 'Night'
    GROUP BY e.experiment_group, w.week_number, w.week_start
),
weekly_rates AS (
    SELECT
        experiment_group,
        week_number,
        week_start,
        assigned_users,
        night_orders,
        night_orders / NULLIF(assigned_users,0) AS orders_per_assigned_user
    FROM weekly_orders
),
weekly_pivot AS (
    SELECT
        week_number,
        week_start,
        MAX(CASE WHEN LOWER(experiment_group)='control'
                 THEN assigned_users END) AS control_assigned_users,
        MAX(CASE WHEN LOWER(experiment_group)='control'
                 THEN night_orders END) AS control_night_orders,
        MAX(CASE WHEN LOWER(experiment_group)='control'
                 THEN orders_per_assigned_user END) AS control_orders_per_user,
        MAX(CASE WHEN LOWER(experiment_group)='free_delivery'
                 THEN assigned_users END) AS free_assigned_users,
        MAX(CASE WHEN LOWER(experiment_group)='free_delivery'
                 THEN night_orders END) AS free_night_orders,
        MAX(CASE WHEN LOWER(experiment_group)='free_delivery'
                 THEN orders_per_assigned_user END) AS free_orders_per_user
    FROM weekly_rates
    GROUP BY week_number, week_start
)
SELECT
    week_number AS experiment_week,
    week_start,
    control_assigned_users,
    control_night_orders,
    ROUND(control_orders_per_user,4) AS control_orders_per_assigned_user,
    free_assigned_users,
    free_night_orders,
    ROUND(free_orders_per_user,4) AS free_orders_per_assigned_user,
    ROUND(100.0 * (free_orders_per_user-control_orders_per_user)
          / NULLIF(control_orders_per_user,0),2) AS lift_percentage
FROM weekly_pivot
ORDER BY week_number;

/* END OF SCRIPT */
