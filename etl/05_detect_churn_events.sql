-- ============================================================
-- 05_detect_churn_events.sql
-- Identifies churned customers from staging and writes
-- confirmed churn events to dw.fact_churn_events.
--
-- Run order: ETL step 5 (after dims and fact_usage are loaded)
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

BEGIN TRANSACTION;

BEGIN TRY

    WITH churned_customers AS (
        SELECT
            dc.CustomerSK,
            -- place churn at end of observed tenure
            CAST(DATEADD(MONTH, src.TenureMonths,
                 CAST(dc.ValidFrom AS DATETIME2)) AS DATE)               AS ChurnDate,
            src.TenureMonths,
            src.Contract,
            -- total lifetime revenue
            ISNULL(TRY_CAST(src.TotalCharges AS DECIMAL(12,2)), 0)      AS TotalCharges
        FROM staging.customers_raw src
        JOIN dw.dim_customer dc
            ON dc.CustomerID = src.CustomerID
           AND dc.IsCurrent  = 1
        WHERE UPPER(src.Churn) = 'YES'
    )
    MERGE dw.fact_churn_events AS tgt
    USING churned_customers AS src
        ON tgt.CustomerSK = src.CustomerSK
    WHEN MATCHED THEN
        UPDATE SET
            tgt.ChurnDateKey        = dd.DateKey,
            tgt.TenureMonthsAtChurn = src.TenureMonths,
            tgt.ContractAtChurn     = src.Contract,
            tgt.TotalRevenueAtChurn = src.TotalCharges,
            tgt.LoadedAt            = SYSUTCDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (CustomerSK, ChurnDateKey, TenureMonthsAtChurn,
                ContractAtChurn, TotalRevenueAtChurn)
        VALUES (src.CustomerSK,
                (SELECT dd2.DateKey FROM dw.dim_date dd2
                 WHERE dd2.FullDate = src.ChurnDate),
                src.TenureMonths, src.Contract, src.TotalCharges)
    -- outer join trick to resolve DateKey inside MERGE
    OPTION (RECOMPILE);

    COMMIT TRANSACTION;

    SELECT
        COUNT(*)                                        AS TotalChurnEvents,
        CAST(AVG(CAST(TenureMonthsAtChurn AS FLOAT))
             AS DECIMAL(10,2))                          AS AvgTenureAtChurn,
        AVG(TotalRevenueAtChurn)                        AS AvgLifetimeRevenue
    FROM dw.fact_churn_events;

END TRY
BEGIN CATCH

    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;

END CATCH;
GO
