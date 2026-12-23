-- Build monthly cohort retention matrix (1 row = 1 cohort_month x 1 cohort_index).
-- Input: customer_month (from 02_lifecycle_kpi.sql).

DROP TABLE IF EXISTS cohort_retention_long;

-- Preserve NULL (not 0) when activity_month > max_month; flag 2011-12 as partial month.
CREATE TABLE cohort_retention_long AS
WITH bounds AS (
    SELECT
        MIN(order_month) AS min_month,
        MAX(order_month) AS max_month
    FROM customer_month
),
cohort_sizes AS (
    SELECT
        cohort_month,
        COUNT(*) AS cohort_size
    FROM customer_month
    WHERE order_month = cohort_month
    GROUP BY cohort_month
),
cohort_activity AS (
    SELECT
        cohort_month,
        CAST(
            (EXTRACT(YEAR FROM order_month) - EXTRACT(YEAR FROM cohort_month)) * 12
            + (EXTRACT(MONTH FROM order_month) - EXTRACT(MONTH FROM cohort_month))
        AS INTEGER) AS cohort_index,
        COUNT(*) AS retained_customers,
        ROUND(SUM(revenue_in_month), 2) AS cohort_month_revenue_gbp
    FROM customer_month
    GROUP BY 1, 2
),
max_idx AS (
    SELECT MAX(cohort_index) AS max_cohort_index FROM cohort_activity
),
index_series AS (
    SELECT generate_series AS cohort_index
    FROM generate_series(0, (SELECT max_cohort_index FROM max_idx))
),
grid AS (
    SELECT
        cs.cohort_month,
        cs.cohort_size,
        idx.cohort_index,
        CAST(cs.cohort_month + (idx.cohort_index * INTERVAL '1 month') AS DATE) AS activity_month,
        b.max_month
    FROM cohort_sizes cs
    CROSS JOIN index_series idx
    CROSS JOIN bounds b
)
SELECT
    g.cohort_month,
    g.cohort_size,
    g.cohort_index,
    g.activity_month,
    CASE
        WHEN g.activity_month > g.max_month THEN FALSE
        ELSE TRUE
    END AS is_mature_window,
    CASE
        WHEN g.activity_month = DATE '2011-12-01' THEN TRUE
        ELSE FALSE
    END AS is_partial_month,
    CASE
        WHEN g.activity_month > g.max_month THEN NULL
        ELSE COALESCE(ca.retained_customers, 0)
    END AS retained_customers,
    CASE
        WHEN g.activity_month > g.max_month THEN NULL
        ELSE ROUND(
            100.0 * COALESCE(ca.retained_customers, 0) / NULLIF(g.cohort_size, 0),
            2
        )
    END AS retention_rate_pct,
    CASE
        WHEN g.activity_month > g.max_month THEN NULL
        ELSE COALESCE(ca.cohort_month_revenue_gbp, 0)
    END AS cohort_revenue_gbp
FROM grid g
LEFT JOIN cohort_activity ca
    ON g.cohort_month = ca.cohort_month
   AND g.cohort_index = ca.cohort_index
ORDER BY g.cohort_month, g.cohort_index;
