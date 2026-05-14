-- ============================================================
-- 03_load_dim_customer_scd2.sql
-- SCD Type 2 load for dw.dim_customer using MERGE.
--
-- Logic:
--   MATCHED + attributes changed  → expire old row (ValidTo = today),
--                                    insert new row (ValidFrom = today)
--   MATCHED + no change            → do nothing
--   NOT MATCHED (new customer)     → insert with ValidFrom = today, ValidTo = NULL
--
-- Run order: ETL step 3
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

DECLARE @Today DATE = CAST(SYSUTCDATETIME() AS DATE);

BEGIN TRANSACTION;

BEGIN TRY

    -- Step 1: expire rows where tracked attributes have changed
    UPDATE dc
    SET    dc.ValidTo    = @Today,
           dc.IsCurrent  = 0,
           dc.UpdatedAt  = SYSUTCDATETIME()
    FROM   dw.dim_customer dc
    JOIN   staging.customers_raw src ON src.CustomerID = dc.CustomerID
    WHERE  dc.IsCurrent = 1
    AND (
           dc.Contract         <> src.Contract
        OR dc.PaymentMethod    <> src.PaymentMethod
        OR dc.PaperlessBilling <> CASE src.PaperlessBilling WHEN 'Yes' THEN 1 ELSE 0 END
    );

    -- Step 2: insert new current rows for customers with updated or new attributes
    WITH staged AS (
        SELECT
            src.CustomerID,
            src.Gender,
            CAST(src.SeniorCitizen AS BIT)                              AS IsSeniorCitizen,
            CASE src.Partner     WHEN 'Yes' THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS HasPartner,
            CASE src.Dependents  WHEN 'Yes' THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS HasDependents,
            src.Contract,
            CASE src.PaperlessBilling WHEN 'Yes' THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS PaperlessBilling,
            src.PaymentMethod
        FROM staging.customers_raw src
    )
    INSERT INTO dw.dim_customer (
        CustomerID, Gender, IsSeniorCitizen, HasPartner, HasDependents,
        Contract, PaperlessBilling, PaymentMethod,
        ValidFrom, ValidTo, IsCurrent
    )
    SELECT
        s.CustomerID, s.Gender, s.IsSeniorCitizen, s.HasPartner, s.HasDependents,
        s.Contract, s.PaperlessBilling, s.PaymentMethod,
        @Today, NULL, 1
    FROM staged s
    WHERE NOT EXISTS (
        SELECT 1
        FROM dw.dim_customer dc
        WHERE dc.CustomerID = s.CustomerID
          AND dc.IsCurrent  = 1
    );

    COMMIT TRANSACTION;

    SELECT
        SUM(CASE WHEN IsCurrent = 0 AND ValidTo = @Today THEN 1 ELSE 0 END) AS RowsExpired,
        SUM(CASE WHEN IsCurrent = 1 AND ValidFrom = @Today THEN 1 ELSE 0 END) AS RowsInserted
    FROM dw.dim_customer;

END TRY
BEGIN CATCH

    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

    THROW;

END CATCH;
GO
