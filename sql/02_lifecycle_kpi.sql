-- Compute customer lifecycle KPIs (New/Returning/Repeat) and repeat purchase intervals.
-- Input: clean_orders (from 01_data_cleaning.sql).

DROP TABLE IF EXISTS customer_first_purchase;
DROP TABLE IF EXISTS customer_month;
DROP TABLE IF EXISTS monthly_lifecycle_kpis;
DROP TABLE IF EXISTS purchase_intervals;
DROP TABLE IF EXISTS purchase_interval_summary;

-- Derive first_purchase_date over full history before any reporting period filter.
CREATE TABLE customer_first_purchase AS
SELECT
    customer_id,
    MIN(order_date)                                      AS first_purchase_date,
    MAX(order_date)                                      AS last_purchase_date,
    CAST(DATE_TRUNC('month', MIN(order_date)) AS DATE)   AS cohort_month,
    COUNT(*)                                             AS total_valid_orders,
    CAST(SUM(order_revenue) AS NUMERIC(18, 4))           AS lifetime_revenue,
    CASE WHEN COUNT(*) >= 2 THEN TRUE ELSE FALSE END     AS is_repeat_customer
FROM clean_orders
GROUP BY customer_id;

-- Active customer-month table (1 row = 1 customer_id x 1 active order_month).
CREATE TABLE customer_month AS
SELECT
    o.customer_id,
    o.order_month,
    o.is_partial_month,
    fp.cohort_month,
    CASE
        WHEN o.order_month = fp.cohort_month THEN 'New'
        ELSE 'Returning'
    END                                          AS customer_type,
    COUNT(*)                                     AS orders_in_month,
    CAST(SUM(o.order_revenue) AS NUMERIC(18, 4)) AS revenue_in_month
FROM clean_orders o
INNER JOIN customer_first_purchase fp
    ON o.customer_id = fp.customer_id
GROUP BY
    o.customer_id,
    o.order_month,
    o.is_partial_month,
    fp.cohort_month;

-- Monthly lifecycle KPIs; Returning = post-cohort month, Repeat = >= 2 cumulative orders.
CREATE TABLE monthly_lifecycle_kpis AS
WITH cust_running_orders AS (
    SELECT
        customer_id,
        order_month,
        SUM(orders_in_month) OVER (
            PARTITION BY customer_id
            ORDER BY order_month
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_orders_to_month
    FROM customer_month
),
cm_enriched AS (
    SELECT
        cm.*,
        cro.cumulative_orders_to_month
    FROM customer_month cm
    INNER JOIN cust_running_orders cro
        ON cm.customer_id = cro.customer_id
       AND cm.order_month = cro.order_month
)
SELECT
    order_month,
    BOOL_OR(is_partial_month)                                                  AS is_partial_month,
    COUNT(*)                                                                   AS active_customers,
    COUNT(*) FILTER (WHERE customer_type = 'New')                              AS new_customers,
    COUNT(*) FILTER (WHERE customer_type = 'Returning')                        AS returning_customers,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE customer_type = 'Returning')
        / NULLIF(COUNT(*), 0), 2
    )                                                                          AS returning_customer_pct,
    COUNT(*) FILTER (WHERE cumulative_orders_to_month >= 2)                    AS repeat_active_customers,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE cumulative_orders_to_month >= 2)
        / NULLIF(COUNT(*), 0), 2
    )                                                                          AS repeat_active_pct,
    SUM(orders_in_month)                                                       AS total_orders,
    ROUND(SUM(revenue_in_month), 2)                                            AS total_revenue_gbp,
    COALESCE(ROUND(SUM(revenue_in_month) FILTER (WHERE customer_type = 'New'), 2), 0)       AS new_revenue_gbp,
    COALESCE(ROUND(SUM(revenue_in_month) FILTER (WHERE customer_type = 'Returning'), 2), 0) AS returning_revenue_gbp,
    COALESCE(ROUND(
        100.0 * SUM(revenue_in_month) FILTER (WHERE customer_type = 'Returning')
        / NULLIF(SUM(revenue_in_month), 0), 2
    ), 0)                                                                                   AS returning_revenue_pct,
    ROUND(SUM(revenue_in_month) / NULLIF(SUM(orders_in_month), 0), 2)          AS aov_gbp
FROM cm_enriched
GROUP BY order_month
ORDER BY order_month;

-- Consecutive repeat order pairs (1 row = 1 pair); retains same-day orders (0d) via is_same_day_order.
CREATE TABLE purchase_intervals AS
WITH ordered_invoices AS (
    SELECT
        customer_id,
        invoice,
        order_date,
        order_timestamp,
        order_revenue,
        LAG(order_date) OVER (
            PARTITION BY customer_id
            ORDER BY order_date, order_timestamp, invoice
        ) AS prev_order_date,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date, order_timestamp, invoice
        ) AS order_seq
    FROM clean_orders
)
SELECT
    customer_id,
    invoice,
    order_seq,
    prev_order_date,
    order_date,
    CAST(order_date - prev_order_date AS INTEGER) AS interval_days,
    CASE WHEN (order_date - prev_order_date) = 0 THEN TRUE ELSE FALSE END AS is_same_day_order
FROM ordered_invoices
WHERE prev_order_date IS NOT NULL;

-- Purchase interval distribution percentiles for all consecutive pairs vs. cross-day pairs.
CREATE TABLE purchase_interval_summary AS
SELECT
    'all_consecutive_orders' AS scope,
    COUNT(*)                                                                  AS interval_pairs,
    COUNT(DISTINCT customer_id)                                               AS repeat_customers_count,
    ROUND(AVG(interval_days), 2)                                              AS avg_days,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY interval_days), 2)     AS p25_days,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY interval_days), 2)     AS median_p50_days,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY interval_days), 2)     AS p75_days,
    ROUND(PERCENTILE_CONT(0.80) WITHIN GROUP (ORDER BY interval_days), 2)     AS p80_days,
    ROUND(PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY interval_days), 2)     AS p90_days,
    MAX(interval_days)                                                        AS max_days
FROM purchase_intervals

UNION ALL

SELECT
    'cross_day_orders_only' AS scope,
    COUNT(*)                                                                  AS interval_pairs,
    COUNT(DISTINCT customer_id)                                               AS repeat_customers_count,
    ROUND(AVG(interval_days), 2)                                              AS avg_days,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY interval_days), 2)     AS p25_days,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY interval_days), 2)     AS median_p50_days,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY interval_days), 2)     AS p75_days,
    ROUND(PERCENTILE_CONT(0.80) WITHIN GROUP (ORDER BY interval_days), 2)     AS p80_days,
    ROUND(PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY interval_days), 2)     AS p90_days,
    MAX(interval_days)                                                        AS max_days
FROM purchase_intervals
WHERE interval_days > 0;
