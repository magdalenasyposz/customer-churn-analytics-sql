-- ============================================================
-- 01_load_staging.sql
-- Example BULK INSERT / data load into staging tables.
-- In production this is typically driven by SSIS, ADF, or
-- the Python data pipeline (python/extract_ml_features.py).
--
-- Run order: ETL step 1
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- Truncate staging before each full load
TRUNCATE TABLE staging.customers_raw;
TRUNCATE TABLE staging.usage_monthly_raw;
TRUNCATE TABLE staging.support_tickets_raw;
TRUNCATE TABLE staging.payments_raw;
GO

-- ---- customers ----
-- Replace the file path with your actual export location
BULK INSERT staging.customers_raw
FROM 'C:\DataExports\telco_customers.csv'
WITH (
    FIRSTROW        = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '\n',
    TABLOCK,
    FORMAT          = 'CSV',
    CODEPAGE        = '65001'   -- UTF-8
);
GO

-- ---- monthly usage ----
BULK INSERT staging.usage_monthly_raw
FROM 'C:\DataExports\telco_usage_monthly.csv'
WITH (
    FIRSTROW        = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '\n',
    TABLOCK,
    FORMAT          = 'CSV'
);
GO

-- ---- support tickets ----
BULK INSERT staging.support_tickets_raw
FROM 'C:\DataExports\telco_support_tickets.csv'
WITH (
    FIRSTROW        = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '\n',
    TABLOCK,
    FORMAT          = 'CSV'
);
GO

-- ---- payments ----
BULK INSERT staging.payments_raw
FROM 'C:\DataExports\telco_payments.csv'
WITH (
    FIRSTROW        = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '\n',
    TABLOCK,
    FORMAT          = 'CSV'
);
GO

-- Quick row count check after load
SELECT 'staging.customers_raw'      AS TableName, COUNT(*) AS RowCount FROM staging.customers_raw
UNION ALL
SELECT 'staging.usage_monthly_raw',                COUNT(*) FROM staging.usage_monthly_raw
UNION ALL
SELECT 'staging.support_tickets_raw',              COUNT(*) FROM staging.support_tickets_raw
UNION ALL
SELECT 'staging.payments_raw',                     COUNT(*) FROM staging.payments_raw;
GO
