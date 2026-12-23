-- Staging DDL and local CSV ingestion for raw_online_retail.
-- Run once before 01_data_cleaning.sql (key codes kept as TEXT before validation).

DROP TABLE IF EXISTS raw_online_retail;
CREATE TABLE raw_online_retail (
    invoice       TEXT,
    stock_code    TEXT,
    description   TEXT,
    quantity      INTEGER,
    invoice_date  TIMESTAMP,
    price         NUMERIC(18, 4),
    customer_id   TEXT,
    country       TEXT,
    source_sheet  TEXT
);

-- Uncomment and run via psql from repo root to load local CSV:
-- \copy raw_online_retail (invoice, stock_code, description, quantity, invoice_date, price, customer_id, country, source_sheet) FROM 'data/raw/online_retail_II.csv' WITH (FORMAT csv, HEADER true, NULL '');
