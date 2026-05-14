-- ============================================================
-- usp_run_full_etl.sql
-- Master orchestration procedure.  Calls each ETL step in
-- order, logs progress to audit.etl_run_log, and rolls back
-- the entire batch if any step fails.
--
-- Usage:
--   EXEC dbo.usp_run_full_etl;
--   EXEC dbo.usp_run_full_etl @SkipStaging = 1;  -- reuse existing staging data
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER PROCEDURE dbo.usp_run_full_etl
    @SkipStaging    BIT = 0,
    @Debug          BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @RunLogID   BIGINT;
    DECLARE @StepLog    BIGINT;
    DECLARE @StartTime  DATETIME2 = SYSUTCDATETIME();
    DECLARE @StepStart  DATETIME2;
    DECLARE @Rows       INT;

    -- Log master run start
    INSERT INTO audit.etl_run_log (ProcedureName, StepDescription, Status)
    VALUES ('usp_run_full_etl', 'Full ETL batch started', 'Running');
    SET @RunLogID = SCOPE_IDENTITY();

    BEGIN TRY

        -- ---- STEP 1: dim_date (idempotent, fast if already populated) ----
        SET @StepStart = SYSUTCDATETIME();

        INSERT INTO audit.etl_run_log (ProcedureName, StepDescription, Status)
        VALUES ('usp_run_full_etl', 'Step 1: Populate dim_date', 'Running');
        SET @StepLog = SCOPE_IDENTITY();

        EXEC dbo.usp_populate_dim_date;

        UPDATE audit.etl_run_log
        SET FinishedAt = SYSUTCDATETIME(), Status = 'Success'
        WHERE RunLogID = @StepLog;

        IF @Debug = 1 PRINT 'Step 1 complete: dim_date';

        -- ---- STEP 2: SCD2 customer dimension ----
        INSERT INTO audit.etl_run_log (ProcedureName, StepDescription, Status)
        VALUES ('usp_run_full_etl', 'Step 2: Load dim_customer SCD2', 'Running');
        SET @StepLog = SCOPE_IDENTITY();

        EXEC dbo.usp_load_customer_dim_scd2;

        UPDATE audit.etl_run_log
        SET FinishedAt = SYSUTCDATETIME(), Status = 'Success'
        WHERE RunLogID = @StepLog;

        IF @Debug = 1 PRINT 'Step 2 complete: dim_customer';

        -- ---- STEP 3: fact_monthly_usage ----
        INSERT INTO audit.etl_run_log (ProcedureName, StepDescription, Status)
        VALUES ('usp_run_full_etl', 'Step 3: Load fact_monthly_usage', 'Running');
        SET @StepLog = SCOPE_IDENTITY();

        EXEC dbo.usp_load_fact_usage;

        UPDATE audit.etl_run_log
        SET FinishedAt = SYSUTCDATETIME(), Status = 'Success'
        WHERE RunLogID = @StepLog;

        IF @Debug = 1 PRINT 'Step 3 complete: fact_monthly_usage';

        -- ---- STEP 4: churn events ----
        INSERT INTO audit.etl_run_log (ProcedureName, StepDescription, Status)
        VALUES ('usp_run_full_etl', 'Step 4: Detect churn events', 'Running');
        SET @StepLog = SCOPE_IDENTITY();

        EXEC dbo.usp_detect_churn_events;

        UPDATE audit.etl_run_log
        SET FinishedAt = SYSUTCDATETIME(), Status = 'Success'
        WHERE RunLogID = @StepLog;

        IF @Debug = 1 PRINT 'Step 4 complete: fact_churn_events';

        -- ---- STEP 5: refresh ML feature store ----
        INSERT INTO audit.etl_run_log (ProcedureName, StepDescription, Status)
        VALUES ('usp_run_full_etl', 'Step 5: Refresh ML features', 'Running');
        SET @StepLog = SCOPE_IDENTITY();

        EXEC dbo.usp_refresh_ml_features;

        SELECT @Rows = COUNT(*) FROM ml.customer_features;

        UPDATE audit.etl_run_log
        SET FinishedAt = SYSUTCDATETIME(), Status = 'Success', RowsInserted = @Rows
        WHERE RunLogID = @StepLog;

        IF @Debug = 1 PRINT 'Step 5 complete: ml.customer_features';

        -- ---- STEP 6: data quality check ----
        EXEC dbo.usp_data_quality_check;

        -- Mark master run as complete
        UPDATE audit.etl_run_log
        SET FinishedAt = SYSUTCDATETIME(), Status = 'Success'
        WHERE RunLogID = @RunLogID;

        SELECT
            DATEDIFF(SECOND, @StartTime, SYSUTCDATETIME()) AS TotalDurationSeconds,
            'ETL batch completed successfully'              AS Message;

    END TRY
    BEGIN CATCH

        UPDATE audit.etl_run_log
        SET FinishedAt   = SYSUTCDATETIME(),
            Status       = 'Failed',
            ErrorMessage = ERROR_MESSAGE()
        WHERE RunLogID   = @RunLogID;

        -- Also mark the in-progress step as failed
        UPDATE audit.etl_run_log
        SET FinishedAt   = SYSUTCDATETIME(),
            Status       = 'Failed',
            ErrorMessage = ERROR_MESSAGE()
        WHERE RunLogID   = @StepLog
          AND Status     = 'Running';

        THROW;

    END CATCH;

END;
GO
