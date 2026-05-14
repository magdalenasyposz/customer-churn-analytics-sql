-- ============================================================
-- usp_data_quality_check.sql
-- Runs a suite of data quality assertions and writes results
-- to audit.data_quality_results.
-- Returns non-zero exit code if any Critical check fails.
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER PROCEDURE dbo.usp_data_quality_check
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CheckTime  DATETIME2 = SYSUTCDATETIME();
    DECLARE @CriticalFailures INT = 0;

    -- Temporary staging table for all check results
    CREATE TABLE #dq_results (
        SchemaName      NVARCHAR(50),
        TableName       NVARCHAR(100),
        CheckName       NVARCHAR(100),
        CheckType       NVARCHAR(50),
        TotalRows       BIGINT,
        PassedRows      BIGINT,
        FailedRows      BIGINT,
        Severity        NVARCHAR(10),
        Details         NVARCHAR(MAX)
    );

    -- --------------------------------------------------------
    -- 1. COMPLETENESS: staging.customers_raw — no null CustomerID
    -- --------------------------------------------------------
    INSERT INTO #dq_results
    SELECT
        'staging', 'customers_raw',
        'CustomerID not null', 'Completeness',
        COUNT(*),
        SUM(CASE WHEN CustomerID IS NOT NULL THEN 1 ELSE 0 END),
        SUM(CASE WHEN CustomerID IS NULL     THEN 1 ELSE 0 END),
        'Critical',
        'CustomerID must be populated for every staging row'
    FROM staging.customers_raw;

    -- --------------------------------------------------------
    -- 2. UNIQUENESS: staging.customers_raw — no duplicate CustomerIDs
    -- --------------------------------------------------------
    INSERT INTO #dq_results
    SELECT
        'staging', 'customers_raw',
        'CustomerID unique', 'Uniqueness',
        COUNT(*),
        COUNT(DISTINCT CustomerID),
        COUNT(*) - COUNT(DISTINCT CustomerID),
        'Critical',
        'Duplicate CustomerIDs found in staging'
    FROM staging.customers_raw;

    -- --------------------------------------------------------
    -- 3. RANGE: MonthlyCharges between 0 and 500
    -- --------------------------------------------------------
    INSERT INTO #dq_results
    SELECT
        'staging', 'customers_raw',
        'MonthlyCharges range [0, 500]', 'Range',
        COUNT(*),
        SUM(CASE WHEN MonthlyCharges BETWEEN 0 AND 500 THEN 1 ELSE 0 END),
        SUM(CASE WHEN MonthlyCharges NOT BETWEEN 0 AND 500
                  OR MonthlyCharges IS NULL THEN 1 ELSE 0 END),
        'Warning',
        'MonthlyCharges outside expected range 0–500'
    FROM staging.customers_raw;

    -- --------------------------------------------------------
    -- 4. REFERENTIAL: dw.fact_monthly_usage -> dw.dim_customer
    -- --------------------------------------------------------
    INSERT INTO #dq_results
    SELECT
        'dw', 'fact_monthly_usage',
        'CustomerSK exists in dim_customer', 'Referential',
        COUNT(*),
        SUM(CASE WHEN dc.CustomerSK IS NOT NULL THEN 1 ELSE 0 END),
        SUM(CASE WHEN dc.CustomerSK IS NULL     THEN 1 ELSE 0 END),
        'Critical',
        'Orphaned CustomerSK references in fact_monthly_usage'
    FROM dw.fact_monthly_usage f
    LEFT JOIN dw.dim_customer dc ON dc.CustomerSK = f.CustomerSK;

    -- --------------------------------------------------------
    -- 5. COMPLETENESS: ml.customer_features — TenureMonths not null
    -- --------------------------------------------------------
    INSERT INTO #dq_results
    SELECT
        'ml', 'customer_features',
        'TenureMonths not null', 'Completeness',
        COUNT(*),
        SUM(CASE WHEN TenureMonths IS NOT NULL THEN 1 ELSE 0 END),
        SUM(CASE WHEN TenureMonths IS NULL     THEN 1 ELSE 0 END),
        'Warning',
        'TenureMonths missing in feature store'
    FROM ml.customer_features
    WHERE SnapshotDate = CAST(SYSUTCDATETIME() AS DATE);

    -- --------------------------------------------------------
    -- 6. FRESHNESS: dim_date covers today
    -- --------------------------------------------------------
    INSERT INTO #dq_results
    SELECT
        'dw', 'dim_date',
        'dim_date covers today', 'Completeness',
        1,
        CASE WHEN EXISTS (
            SELECT 1 FROM dw.dim_date
            WHERE FullDate = CAST(SYSUTCDATETIME() AS DATE)
        ) THEN 1 ELSE 0 END,
        CASE WHEN EXISTS (
            SELECT 1 FROM dw.dim_date
            WHERE FullDate = CAST(SYSUTCDATETIME() AS DATE)
        ) THEN 0 ELSE 1 END,
        'Critical',
        'dim_date must include today for ETL to work correctly'
    ;

    -- --------------------------------------------------------
    -- Persist results to audit table
    -- --------------------------------------------------------
    INSERT INTO audit.data_quality_results (
        CheckRunAt, SchemaName, TableName, CheckName,
        CheckType, TotalRows, PassedRows, FailedRows, Severity, Details
    )
    SELECT
        @CheckTime, SchemaName, TableName, CheckName,
        CheckType, TotalRows, PassedRows, FailedRows, Severity, Details
    FROM #dq_results;

    -- Count critical failures
    SELECT @CriticalFailures = COUNT(*)
    FROM #dq_results
    WHERE Severity = 'Critical' AND FailedRows > 0;

    -- Return summary
    SELECT
        CheckType,
        Severity,
        COUNT(*)                            AS CheckCount,
        SUM(FailedRows)                     AS TotalFailedRows
    FROM #dq_results
    GROUP BY CheckType, Severity
    ORDER BY Severity DESC, CheckType;

    DROP TABLE #dq_results;

    IF @CriticalFailures > 0
    BEGIN
        RAISERROR('Data quality check failed: %d critical issue(s) found. See audit.data_quality_results.', 16, 1, @CriticalFailures);
    END;

END;
GO
