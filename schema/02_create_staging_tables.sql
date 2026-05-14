-- ============================================================
-- 02_create_staging_tables.sql
-- Landing zone tables that mirror source system exports.
-- Data is loaded here first, then transformed into dw schema.
-- Compatible with IBM Telco Customer Churn dataset (Kaggle).
--
-- Run order: 2nd
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---------------------------------------------------------
-- staging.customers_raw
-- Direct export from CRM / operational database
-- ---------------------------------------------------------
IF OBJECT_ID('staging.customers_raw', 'U') IS NOT NULL
    DROP TABLE staging.customers_raw;
GO

CREATE TABLE staging.customers_raw (
    CustomerID          NVARCHAR(20)    NOT NULL,
    Gender              NVARCHAR(10)    NULL,
    SeniorCitizen       TINYINT         NULL,   -- 0 / 1
    Partner             NVARCHAR(5)     NULL,   -- Yes / No
    Dependents          NVARCHAR(5)     NULL,
    TenureMonths        INT             NULL,
    PhoneService        NVARCHAR(5)     NULL,
    MultipleLines       NVARCHAR(20)    NULL,
    InternetService     NVARCHAR(20)    NULL,
    OnlineSecurity      NVARCHAR(20)    NULL,
    OnlineBackup        NVARCHAR(20)    NULL,
    DeviceProtection    NVARCHAR(20)    NULL,
    TechSupport         NVARCHAR(20)    NULL,
    StreamingTV         NVARCHAR(20)    NULL,
    StreamingMovies     NVARCHAR(20)    NULL,
    Contract            NVARCHAR(20)    NULL,   -- Month-to-month / One year / Two year
    PaperlessBilling    NVARCHAR(5)     NULL,
    PaymentMethod       NVARCHAR(30)    NULL,
    MonthlyCharges      DECIMAL(10,2)   NULL,
    TotalCharges        NVARCHAR(20)    NULL,   -- source has blanks; loaded as NVARCHAR, cast later
    Churn               NVARCHAR(5)     NULL,   -- Yes / No
    -- ETL metadata
    SourceFile          NVARCHAR(200)   NULL,
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ---------------------------------------------------------
-- staging.usage_monthly_raw
-- Monthly call / data usage per customer
-- ---------------------------------------------------------
IF OBJECT_ID('staging.usage_monthly_raw', 'U') IS NOT NULL
    DROP TABLE staging.usage_monthly_raw;
GO

CREATE TABLE staging.usage_monthly_raw (
    CustomerID          NVARCHAR(20)    NOT NULL,
    UsageYearMonth      CHAR(7)         NOT NULL,   -- 'YYYY-MM'
    DataUsageGB         DECIMAL(10,3)   NULL,
    VoiceMinutes        INT             NULL,
    SMSCount            INT             NULL,
    InternationalCalls  INT             NULL,
    OverageFees         DECIMAL(10,2)   NULL,
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ---------------------------------------------------------
-- staging.support_tickets_raw
-- Customer service / complaint tickets
-- ---------------------------------------------------------
IF OBJECT_ID('staging.support_tickets_raw', 'U') IS NOT NULL
    DROP TABLE staging.support_tickets_raw;
GO

CREATE TABLE staging.support_tickets_raw (
    TicketID            NVARCHAR(30)    NOT NULL,
    CustomerID          NVARCHAR(20)    NOT NULL,
    OpenedDate          NVARCHAR(20)    NULL,   -- text; cast during ETL
    ClosedDate          NVARCHAR(20)    NULL,
    Category            NVARCHAR(50)    NULL,   -- Billing / Technical / Service / Other
    Priority            NVARCHAR(10)    NULL,   -- Low / Medium / High / Critical
    ResolutionStatus    NVARCHAR(20)    NULL,   -- Resolved / Unresolved / Escalated
    SatisfactionScore   TINYINT         NULL,   -- 1-5
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ---------------------------------------------------------
-- staging.payments_raw
-- Payment transaction history
-- ---------------------------------------------------------
IF OBJECT_ID('staging.payments_raw', 'U') IS NOT NULL
    DROP TABLE staging.payments_raw;
GO

CREATE TABLE staging.payments_raw (
    PaymentID           NVARCHAR(30)    NOT NULL,
    CustomerID          NVARCHAR(20)    NOT NULL,
    PaymentDate         NVARCHAR(20)    NULL,
    Amount              NVARCHAR(20)    NULL,   -- text; cast during ETL
    PaymentMethod       NVARCHAR(30)    NULL,
    Status              NVARCHAR(20)    NULL,   -- Paid / Late / Failed / Refunded
    DaysLate            INT             NULL,
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME()
);
GO
