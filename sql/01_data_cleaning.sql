-- Clean raw_online_retail into valid order-item and order-level tables with audit trail.
-- Input: raw_online_retail (loaded via 00_load_data.sql).

DROP TABLE IF EXISTS clean_order_items;
DROP TABLE IF EXISTS clean_orders;
DROP TABLE IF EXISTS data_quality_audit;
DROP TABLE IF EXISTS non_product_code_audit;

-- Deduplicate exact rows, including the 2010-12-01..2010-12-09 overlap across Excel sheets.
CREATE TEMP TABLE stg_deduped AS
WITH ranked AS (
    SELECT
        TRIM(invoice)      AS invoice,
        TRIM(stock_code)   AS stock_code,
        description,
        quantity,
        invoice_date,
        price,
        NULLIF(TRIM(customer_id), '') AS customer_id,
        TRIM(country)      AS country,
        source_sheet,
        ROW_NUMBER() OVER (
            PARTITION BY
                TRIM(invoice),
                TRIM(stock_code),
                COALESCE(description, ''),
                quantity,
                invoice_date,
                price,
                COALESCE(NULLIF(TRIM(customer_id), ''), ''),
                COALESCE(TRIM(country), '')
            ORDER BY source_sheet
        ) AS rn
    FROM raw_online_retail
)
SELECT
    invoice,
    stock_code,
    description,
    quantity,
    invoice_date,
    price,
    customer_id,
    country,
    source_sheet
FROM ranked
WHERE rn = 1;

CREATE TEMP TABLE stg_has_customer AS
SELECT *
FROM stg_deduped
WHERE customer_id IS NOT NULL;

CREATE TEMP TABLE stg_not_cancelled AS
SELECT *
FROM stg_has_customer
WHERE UPPER(invoice) NOT LIKE 'C%';

CREATE TEMP TABLE stg_valid_qty_price AS
SELECT *
FROM stg_not_cancelled
WHERE quantity > 0
  AND price > 0;

-- Audit excluded fee/adjustment/test codes before removal; real product 'SP1002' is retained.
-- Includes 4 defensive codes (CRUK, S, B, AMAZONFEE) from UCI Online Retail variants (0 rows after step 4).
CREATE TABLE non_product_code_audit AS
SELECT
    UPPER(stock_code)                  AS stock_code_upper,
    COUNT(*)                           AS line_count,
    COUNT(DISTINCT invoice)            AS affected_invoices,
    ROUND(SUM(quantity * price), 2)    AS excluded_revenue_gbp,
    MIN(description)                   AS sample_description
FROM stg_valid_qty_price
WHERE UPPER(stock_code) IN (
    'POST', 'DOT', 'M', 'BANK CHARGES', 'ADJUST', 'ADJUST2',
    'D', 'CRUK', 'S', 'B', 'C2', 'PADS', 'TEST001', 'TEST002', 'AMAZONFEE'
)
GROUP BY UPPER(stock_code)
ORDER BY line_count DESC;

-- Valid SKU line items after excluding non-product codes.
CREATE TABLE clean_order_items AS
SELECT
    invoice,
    stock_code,
    description,
    quantity,
    invoice_date,
    CAST(invoice_date AS DATE)                          AS order_date,
    CAST(DATE_TRUNC('month', invoice_date) AS DATE)     AS order_month,
    price,
    CAST(quantity * price AS NUMERIC(18, 4))            AS line_revenue,
    customer_id,
    country,
    source_sheet
FROM stg_valid_qty_price
WHERE UPPER(stock_code) NOT IN (
    'POST', 'DOT', 'M', 'BANK CHARGES', 'ADJUST', 'ADJUST2',
    'D', 'CRUK', 'S', 'B', 'C2', 'PADS', 'TEST001', 'TEST002', 'AMAZONFEE'
);

-- Sequential row-drop audit waterfall from raw_online_retail to clean_order_items.
CREATE TABLE data_quality_audit AS
WITH counts AS (
    SELECT
        (SELECT COUNT(*) FROM raw_online_retail)    AS c0_raw,
        (SELECT COUNT(*) FROM stg_deduped)          AS c1_deduped,
        (SELECT COUNT(*) FROM stg_has_customer)     AS c2_has_cust,
        (SELECT COUNT(*) FROM stg_not_cancelled)    AS c3_not_cancel,
        (SELECT COUNT(*) FROM stg_valid_qty_price)  AS c4_valid_qp,
        (SELECT COUNT(*) FROM clean_order_items)    AS c5_clean_items
)
SELECT
    step_no,
    step_name,
    rule_description,
    rows_removed,
    ROUND(100.0 * rows_removed / NULLIF(raw_total, 0), 2) AS pct_of_raw,
    rows_remaining,
    ROUND(100.0 * rows_remaining / NULLIF(raw_total, 0), 2) AS pct_remaining_of_raw
FROM (
    SELECT 0 AS step_no, '0. Raw Input' AS step_name,
           'Combined Year 2009-2010 & Year 2010-2011 sheets' AS rule_description,
           0 AS rows_removed, c0_raw AS rows_remaining, c0_raw AS raw_total FROM counts
    UNION ALL
    SELECT 1, '1. Exact Duplicates',
           'Deduplicate identical 8-column records (incl. Dec 2010 sheet overlap)',
           c0_raw - c1_deduped, c1_deduped, c0_raw FROM counts
    UNION ALL
    SELECT 2, '2. Missing Customer ID',
           'Remove rows where customer_id IS NULL or blank',
           c1_deduped - c2_has_cust, c2_has_cust, c0_raw FROM counts
    UNION ALL
    SELECT 3, '3. Cancelled Invoices',
           'Remove credit notes / cancellations (invoice LIKE ''C%'')',
           c2_has_cust - c3_not_cancel, c3_not_cancel, c0_raw FROM counts
    UNION ALL
    SELECT 4, '4. Invalid Qty/Price',
           'Remove rows where quantity <= 0 OR price <= 0',
           c3_not_cancel - c4_valid_qp, c4_valid_qp, c0_raw FROM counts
    UNION ALL
    SELECT 5, '5. Non-Product Codes',
           'Remove fees, adjustments, postage & test SKUs (POST, M, C2, ADJUST, BANK CHARGES, PADS, DOT, D, TEST001/002)',
           c4_valid_qp - c5_clean_items, c5_clean_items, c0_raw FROM counts
) audit_steps
ORDER BY step_no;

-- Valid orders (1 row = 1 invoice); 2011-12 is flagged partial since data ends 2011-12-09.
CREATE TABLE clean_orders AS
SELECT
    invoice,
    MIN(customer_id)                                              AS customer_id,
    MIN(country)                                                  AS country,
    MIN(invoice_date)                                             AS order_timestamp,
    CAST(MIN(invoice_date) AS DATE)                               AS order_date,
    CAST(DATE_TRUNC('month', MIN(invoice_date)) AS DATE)          AS order_month,
    CASE
        WHEN CAST(DATE_TRUNC('month', MIN(invoice_date)) AS DATE) = DATE '2011-12-01'
        THEN TRUE ELSE FALSE
    END                                                           AS is_partial_month,
    CAST(SUM(line_revenue) AS NUMERIC(18, 4))                     AS order_revenue,
    SUM(quantity)                                                 AS total_units,
    COUNT(*)                                                      AS sku_count
FROM clean_order_items
GROUP BY invoice;
