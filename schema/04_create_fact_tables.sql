-- ============================================================
-- 04_create_fact_tables.sql
-- Fact tables for the star schema.
-- All foreign keys reference dw dimension surrogate keys.
--
-- Run order: 4th
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---------------------------------------------------------
-- dw.fact_monthly_usage
-- Grain: one row per customer per calendar month
-- ---------------------------------------------------------
IF OBJECT_ID('dw.fact_monthly_usage', 'U') IS NOT NULL
    DROP TABLE dw.fact_monthly_usage;
GO

CREATE TABLE dw.fact_monthly_usage (
    UsageSK             BIGINT          NOT NULL IDENTITY(1,1),
    CustomerSK          INT             NOT NULL,
    DateKey             INT             NOT NULL,   -- first day of the month
    ProductBundleKey    INT             NOT NULL,
    -- measures
    MonthlyCharges      DECIMAL(10,2)   NOT NULL DEFAULT 0,
    OverageFees         DECIMAL(10,2)   NOT NULL DEFAULT 0,
    TotalMonthRevenue   AS (MonthlyCharges + OverageFees) PERSISTED,
    DataUsageGB         DECIMAL(10,3)   NULL,
    VoiceMinutes        INT             NULL,
    SMSCount            INT             NULL,
    InternationalCalls  INT             NULL,
    -- audit
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_fact_monthly_usage    PRIMARY KEY CLUSTERED (UsageSK),
    CONSTRAINT FK_fmu_customer          FOREIGN KEY (CustomerSK)       REFERENCES dw.dim_customer      (CustomerSK),
    CONSTRAINT FK_fmu_date              FOREIGN KEY (DateKey)           REFERENCES dw.dim_date          (DateKey),
    CONSTRAINT FK_fmu_product           FOREIGN KEY (ProductBundleKey)  REFERENCES dw.dim_product_bundle(ProductBundleKey)
);
GO

CREATE NONCLUSTERED INDEX IX_fact_monthly_usage_customer_date
    ON dw.fact_monthly_usage (CustomerSK, DateKey)
    INCLUDE (MonthlyCharges, TotalMonthRevenue, DataUsageGB);
GO

-- ---------------------------------------------------------
-- dw.fact_support_tickets
-- Grain: one row per support ticket
-- ---------------------------------------------------------
IF OBJECT_ID('dw.fact_support_tickets', 'U') IS NOT NULL
    DROP TABLE dw.fact_support_tickets;
GO

CREATE TABLE dw.fact_support_tickets (
    TicketSK            BIGINT          NOT NULL IDENTITY(1,1),
    TicketID            NVARCHAR(30)    NOT NULL,
    CustomerSK          INT             NOT NULL,
    OpenDateKey         INT             NOT NULL,
    CloseDateKey        INT             NULL,
    -- measures
    Category            NVARCHAR(50)    NULL,
    Priority            NVARCHAR(10)    NULL,
    ResolutionStatus    NVARCHAR(20)    NULL,
    SatisfactionScore   TINYINT         NULL,
    DaysToResolve       AS (
        CASE WHEN CloseDateKey IS NOT NULL
             THEN DATEDIFF(DAY,
                    CAST(CAST(OpenDateKey  AS CHAR(8)) AS DATE),
                    CAST(CAST(CloseDateKey AS CHAR(8)) AS DATE))
             ELSE NULL
        END
    ) PERSISTED,
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_fact_support_tickets  PRIMARY KEY CLUSTERED (TicketSK),
    CONSTRAINT FK_fst_customer          FOREIGN KEY (CustomerSK)   REFERENCES dw.dim_customer (CustomerSK),
    CONSTRAINT FK_fst_open_date         FOREIGN KEY (OpenDateKey)  REFERENCES dw.dim_date     (DateKey),
    CONSTRAINT FK_fst_close_date        FOREIGN KEY (CloseDateKey) REFERENCES dw.dim_date     (DateKey)
);
GO

-- ---------------------------------------------------------
-- dw.fact_payments
-- Grain: one row per payment transaction
-- ---------------------------------------------------------
IF OBJECT_ID('dw.fact_payments', 'U') IS NOT NULL
    DROP TABLE dw.fact_payments;
GO

CREATE TABLE dw.fact_payments (
    PaymentSK           BIGINT          NOT NULL IDENTITY(1,1),
    PaymentID           NVARCHAR(30)    NOT NULL,
    CustomerSK          INT             NOT NULL,
    PaymentDateKey      INT             NOT NULL,
    -- measures
    Amount              DECIMAL(10,2)   NOT NULL,
    Status              NVARCHAR(20)    NOT NULL,
    DaysLate            INT             NULL    DEFAULT 0,
    IsLatePayment       AS (CASE WHEN DaysLate > 0 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END) PERSISTED,
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_fact_payments         PRIMARY KEY CLUSTERED (PaymentSK),
    CONSTRAINT FK_fp_customer           FOREIGN KEY (CustomerSK)     REFERENCES dw.dim_customer (CustomerSK),
    CONSTRAINT FK_fp_payment_date       FOREIGN KEY (PaymentDateKey) REFERENCES dw.dim_date     (DateKey)
);
GO

-- ---------------------------------------------------------
-- dw.fact_churn_events
-- Grain: one row per confirmed churn event
-- Populated by etl/06_detect_churn_events.sql
-- ---------------------------------------------------------
IF OBJECT_ID('dw.fact_churn_events', 'U') IS NOT NULL
    DROP TABLE dw.fact_churn_events;
GO

CREATE TABLE dw.fact_churn_events (
    ChurnEventSK        BIGINT          NOT NULL IDENTITY(1,1),
    CustomerSK          INT             NOT NULL,
    ChurnDateKey        INT             NOT NULL,
    TenureMonthsAtChurn INT             NULL,
    ContractAtChurn     NVARCHAR(20)    NULL,
    TotalRevenueAtChurn DECIMAL(12,2)   NULL,
    ChurnReason         NVARCHAR(100)   NULL,
    LoadedAt            DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_fact_churn_events     PRIMARY KEY CLUSTERED (ChurnEventSK),
    CONSTRAINT FK_fce_customer          FOREIGN KEY (CustomerSK)   REFERENCES dw.dim_customer (CustomerSK),
    CONSTRAINT FK_fce_churn_date        FOREIGN KEY (ChurnDateKey) REFERENCES dw.dim_date     (DateKey),
    CONSTRAINT UQ_fact_churn_customer   UNIQUE (CustomerSK)
);
GO
