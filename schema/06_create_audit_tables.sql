-- ============================================================
-- 06_create_audit_tables.sql
-- ETL logging and data quality tracking.
--
-- Run order: 6th
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---------------------------------------------------------
-- audit.etl_run_log
-- One row per stored procedure / ETL step execution
-- ---------------------------------------------------------
IF OBJECT_ID('audit.etl_run_log', 'U') IS NOT NULL
    DROP TABLE audit.etl_run_log;
GO

CREATE TABLE audit.etl_run_log (
    RunLogID            BIGINT          NOT NULL IDENTITY(1,1),
    ProcedureName       NVARCHAR(200)   NOT NULL,
    StepDescription     NVARCHAR(500)   NULL,
    StartedAt           DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    FinishedAt          DATETIME2       NULL,
    DurationSeconds     AS (
        CASE WHEN FinishedAt IS NOT NULL
             THEN DATEDIFF(SECOND, StartedAt, FinishedAt)
             ELSE NULL
        END
    ) PERSISTED,
    Status              NVARCHAR(20)    NOT NULL DEFAULT 'Running',   -- Running / Success / Failed
    RowsInserted        INT             NULL,
    RowsUpdated         INT             NULL,
    RowsDeleted         INT             NULL,
    ErrorMessage        NVARCHAR(MAX)   NULL,
    ExecutedBy          NVARCHAR(100)   NOT NULL DEFAULT SYSTEM_USER,
    CONSTRAINT PK_audit_etl_run_log PRIMARY KEY CLUSTERED (RunLogID)
);
GO

-- ---------------------------------------------------------
-- audit.data_quality_results
-- Results of data quality check procedure
-- ---------------------------------------------------------
IF OBJECT_ID('audit.data_quality_results', 'U') IS NOT NULL
    DROP TABLE audit.data_quality_results;
GO

CREATE TABLE audit.data_quality_results (
    QualityCheckID      BIGINT          NOT NULL IDENTITY(1,1),
    CheckRunAt          DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    SchemaName          NVARCHAR(50)    NOT NULL,
    TableName           NVARCHAR(100)   NOT NULL,
    CheckName           NVARCHAR(100)   NOT NULL,
    CheckType           NVARCHAR(50)    NOT NULL,   -- Completeness / Uniqueness / Referential / Range
    TotalRows           BIGINT          NULL,
    PassedRows          BIGINT          NULL,
    FailedRows          BIGINT          NULL,
    PassRate            AS (
        CASE WHEN TotalRows > 0
             THEN CAST(PassedRows AS DECIMAL(10,4)) / TotalRows * 100
             ELSE NULL
        END
    ) PERSISTED,
    Severity            NVARCHAR(10)    NOT NULL DEFAULT 'Warning',  -- Info / Warning / Critical
    Details             NVARCHAR(MAX)   NULL,
    CONSTRAINT PK_audit_dq_results PRIMARY KEY CLUSTERED (QualityCheckID)
);
GO
