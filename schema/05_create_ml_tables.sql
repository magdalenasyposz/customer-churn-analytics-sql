-- ============================================================
-- 05_create_ml_tables.sql
-- Wide feature store and prediction results tables.
-- These tables are the interface between SQL and Python ML.
--
-- Run order: 5th
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---------------------------------------------------------
-- ml.customer_features
-- One row per current customer — ML-ready wide feature set.
-- Refreshed by stored_procedures/usp_refresh_ml_features.sql
-- ---------------------------------------------------------
IF OBJECT_ID('ml.customer_features', 'U') IS NOT NULL
    DROP TABLE ml.customer_features;
GO

CREATE TABLE ml.customer_features (
    CustomerID              NVARCHAR(20)    NOT NULL,
    SnapshotDate            DATE            NOT NULL,
    -- demographic
    IsSeniorCitizen         BIT             NOT NULL DEFAULT 0,
    HasPartner              BIT             NOT NULL DEFAULT 0,
    HasDependents           BIT             NOT NULL DEFAULT 0,
    -- contract
    Contract                NVARCHAR(20)    NULL,
    TenureMonths            INT             NULL,
    MonthlyCharges          DECIMAL(10,2)   NULL,
    TotalCharges            DECIMAL(12,2)   NULL,
    PaperlessBilling        BIT             NOT NULL DEFAULT 0,
    PaymentMethod           NVARCHAR(30)    NULL,
    -- product signals
    ServiceCount            TINYINT         NULL,
    HasPhoneService         BIT             NOT NULL DEFAULT 0,
    InternetServiceType     NVARCHAR(20)    NULL,
    HasStreamingServices    BIT             NOT NULL DEFAULT 0,
    -- usage signals (last 3 months avg)
    Avg3MDataUsageGB        DECIMAL(10,3)   NULL,
    Avg3MVoiceMinutes       DECIMAL(10,2)   NULL,
    Avg3MOverageFees        DECIMAL(10,2)   NULL,
    -- payment behaviour
    LatePaymentCount        INT             NULL    DEFAULT 0,
    AvgDaysLate             DECIMAL(10,2)   NULL,
    LastPaymentDaysAgo      INT             NULL,
    -- support signals
    OpenTicketsCount        INT             NULL    DEFAULT 0,
    TicketsLast6Months      INT             NULL    DEFAULT 0,
    AvgSatisfactionScore    DECIMAL(4,2)    NULL,
    UnresolvedTickets       INT             NULL    DEFAULT 0,
    -- trend features (month-over-month)
    MoMChargeChangePct      DECIMAL(10,4)   NULL,
    MoMDataUsageChangePct   DECIMAL(10,4)   NULL,
    -- target variable (for training dataset)
    ChurnLabel              BIT             NULL,
    -- metadata
    RefreshedAt             DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_ml_customer_features PRIMARY KEY CLUSTERED (CustomerID, SnapshotDate)
);
GO

-- ---------------------------------------------------------
-- ml.churn_predictions
-- Model output written back by Python after inference
-- ---------------------------------------------------------
IF OBJECT_ID('ml.churn_predictions', 'U') IS NOT NULL
    DROP TABLE ml.churn_predictions;
GO

CREATE TABLE ml.churn_predictions (
    PredictionSK            BIGINT          NOT NULL IDENTITY(1,1),
    CustomerID              NVARCHAR(20)    NOT NULL,
    ModelVersion            NVARCHAR(30)    NOT NULL,
    PredictionDate          DATE            NOT NULL,
    ChurnProbability        DECIMAL(8,6)    NOT NULL,
    PredictedChurn          BIT             NOT NULL,
    RiskTier                NVARCHAR(10)    NOT NULL,   -- Low / Medium / High / Critical
    TopFeature1             NVARCHAR(60)    NULL,
    TopFeature2             NVARCHAR(60)    NULL,
    TopFeature3             NVARCHAR(60)    NULL,
    CreatedAt               DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_ml_churn_predictions PRIMARY KEY CLUSTERED (PredictionSK),
    CONSTRAINT UQ_prediction_customer_model_date
        UNIQUE (CustomerID, ModelVersion, PredictionDate)
);
GO

CREATE NONCLUSTERED INDEX IX_predictions_risk
    ON ml.churn_predictions (RiskTier, PredictionDate)
    INCLUDE (CustomerID, ChurnProbability)
    WHERE PredictedChurn = 1;
GO

-- ---------------------------------------------------------
-- ml.model_registry
-- Tracks deployed model versions and performance metrics
-- ---------------------------------------------------------
IF OBJECT_ID('ml.model_registry', 'U') IS NOT NULL
    DROP TABLE ml.model_registry;
GO

CREATE TABLE ml.model_registry (
    ModelVersion        NVARCHAR(30)    NOT NULL,
    AlgorithmName       NVARCHAR(50)    NOT NULL,
    TrainedOn           DATE            NOT NULL,
    TrainSetSize        INT             NULL,
    ValidationROCAUC    DECIMAL(8,6)    NULL,
    ValidationF1Score   DECIMAL(8,6)    NULL,
    ValidationPrecision DECIMAL(8,6)    NULL,
    ValidationRecall    DECIMAL(8,6)    NULL,
    FeatureCount        SMALLINT        NULL,
    HyperParameters     NVARCHAR(MAX)   NULL,   -- JSON blob
    IsActive            BIT             NOT NULL DEFAULT 0,
    Notes               NVARCHAR(500)   NULL,
    CreatedBy           NVARCHAR(100)   NOT NULL DEFAULT SYSTEM_USER,
    CreatedAt           DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_ml_model_registry PRIMARY KEY CLUSTERED (ModelVersion)
);
GO
