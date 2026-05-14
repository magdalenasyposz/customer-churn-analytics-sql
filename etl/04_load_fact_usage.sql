-- ============================================================
-- 04_load_fact_usage.sql
-- Loads dw.fact_monthly_usage from staging.
-- Uses MERGE to handle re-loads safely (idempotent).
--
-- Run order: ETL step 4
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

BEGIN TRANSACTION;

BEGIN TRY

    MERGE dw.fact_monthly_usage AS tgt
    USING (
        SELECT
            dc.CustomerSK,
            -- derive DateKey from YYYY-MM string (use first day of month)
            CAST(FORMAT(CAST(u.UsageYearMonth + '-01' AS DATE), 'yyyyMMdd') AS INT)  AS DateKey,
            -- resolve product bundle key: use a simplified default if no exact match
            ISNULL(pb.ProductBundleKey, 1)                                           AS ProductBundleKey,
            -- clean and cast measures
            ISNULL(cr.MonthlyCharges, 0)                                             AS MonthlyCharges,
            ISNULL(u.OverageFees, 0)                                                 AS OverageFees,
            u.DataUsageGB,
            u.VoiceMinutes,
            u.SMSCount,
            u.InternationalCalls
        FROM staging.usage_monthly_raw u
        JOIN staging.customers_raw     cr  ON cr.CustomerID      = u.CustomerID
        JOIN dw.dim_customer           dc  ON dc.CustomerID      = u.CustomerID
                                          AND dc.IsCurrent       = 1
        LEFT JOIN dw.dim_product_bundle pb  ON pb.PhoneService   = CASE cr.PhoneService    WHEN 'Yes' THEN 1 ELSE 0 END
                                          AND pb.InternetService = cr.InternetService
    ) AS src
    ON (
        tgt.CustomerSK  = src.CustomerSK
    AND tgt.DateKey     = src.DateKey
    )
    WHEN MATCHED THEN
        UPDATE SET
            tgt.MonthlyCharges  = src.MonthlyCharges,
            tgt.OverageFees     = src.OverageFees,
            tgt.DataUsageGB     = src.DataUsageGB,
            tgt.VoiceMinutes    = src.VoiceMinutes,
            tgt.SMSCount        = src.SMSCount,
            tgt.InternationalCalls = src.InternationalCalls,
            tgt.LoadedAt        = SYSUTCDATETIME()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (CustomerSK, DateKey, ProductBundleKey,
                MonthlyCharges, OverageFees, DataUsageGB,
                VoiceMinutes, SMSCount, InternationalCalls)
        VALUES (src.CustomerSK, src.DateKey, src.ProductBundleKey,
                src.MonthlyCharges, src.OverageFees, src.DataUsageGB,
                src.VoiceMinutes, src.SMSCount, src.InternationalCalls);

    DECLARE @merged INT = @@ROWCOUNT;
    COMMIT TRANSACTION;

    SELECT CONCAT('fact_monthly_usage MERGE complete: ', @merged, ' rows affected') AS Result;

END TRY
BEGIN CATCH

    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;

END CATCH;
GO
