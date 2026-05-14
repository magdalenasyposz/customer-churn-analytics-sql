-- ============================================================
-- 03_create_dimension_tables.sql
-- Star-schema dimensions.  dim_customer uses SCD Type 2
-- (Slowly Changing Dimension) to track attribute history.
--
-- Run order: 3rd
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---------------------------------------------------------
-- dw.dim_date
-- Pre-populated date spine (see etl/02_populate_dim_date.sql)
-- ---------------------------------------------------------
IF OBJECT_ID('dw.dim_date', 'U') IS NOT NULL
    DROP TABLE dw.dim_date;
GO

CREATE TABLE dw.dim_date (
    DateKey             INT             NOT NULL,   -- YYYYMMDD surrogate
    FullDate            DATE            NOT NULL,
    DayOfWeek           TINYINT         NOT NULL,   -- 1=Sunday … 7=Saturday
    DayName             NVARCHAR(10)    NOT NULL,
    DayOfMonth          TINYINT         NOT NULL,
    DayOfYear           SMALLINT        NOT NULL,
    WeekOfYear          TINYINT         NOT NULL,
    MonthNumber         TINYINT         NOT NULL,
    MonthName           NVARCHAR(10)    NOT NULL,
    MonthShort          CHAR(3)         NOT NULL,
    Quarter             TINYINT         NOT NULL,
    QuarterName         CHAR(2)         NOT NULL,   -- Q1 … Q4
    Year                SMALLINT        NOT NULL,
    IsWeekend           BIT             NOT NULL,
    IsHoliday           BIT             NOT NULL    DEFAULT 0,
    CONSTRAINT PK_dim_date PRIMARY KEY CLUSTERED (DateKey)
);
GO

-- ---------------------------------------------------------
-- dw.dim_geography
-- Customer billing address / region lookup
-- ---------------------------------------------------------
IF OBJECT_ID('dw.dim_geography', 'U') IS NOT NULL
    DROP TABLE dw.dim_geography;
GO

CREATE TABLE dw.dim_geography (
    GeographyKey        INT             NOT NULL IDENTITY(1,1),
    City                NVARCHAR(100)   NULL,
    StateProvince       NVARCHAR(100)   NULL,
    Country             NVARCHAR(100)   NOT NULL DEFAULT 'United States',
    Region              NVARCHAR(50)    NULL,
    ZipCode             NVARCHAR(10)    NULL,
    CONSTRAINT PK_dim_geography PRIMARY KEY CLUSTERED (GeographyKey)
);
GO

-- ---------------------------------------------------------
-- dw.dim_customer  (SCD Type 2)
-- CustomerSK is the warehouse surrogate key.
-- Multiple rows per customer when attributes change.
-- IsCurrent = 1 marks the active version.
-- ---------------------------------------------------------
IF OBJECT_ID('dw.dim_customer', 'U') IS NOT NULL
    DROP TABLE dw.dim_customer;
GO

CREATE TABLE dw.dim_customer (
    CustomerSK          INT             NOT NULL IDENTITY(1,1),
    CustomerID          NVARCHAR(20)    NOT NULL,   -- business / natural key
    Gender              NVARCHAR(10)    NULL,
    IsSeniorCitizen     BIT             NOT NULL DEFAULT 0,
    HasPartner          BIT             NOT NULL DEFAULT 0,
    HasDependents       BIT             NOT NULL DEFAULT 0,
    Contract            NVARCHAR(20)    NULL,
    PaperlessBilling    BIT             NOT NULL DEFAULT 0,
    PaymentMethod       NVARCHAR(30)    NULL,
    -- SCD2 version control
    ValidFrom           DATE            NOT NULL,
    ValidTo             DATE            NULL,       -- NULL = current record
    IsCurrent           BIT             NOT NULL DEFAULT 1,
    -- audit
    CreatedAt           DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt           DATETIME2       NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_dim_customer PRIMARY KEY CLUSTERED (CustomerSK)
);
GO

CREATE NONCLUSTERED INDEX IX_dim_customer_business_key
    ON dw.dim_customer (CustomerID, IsCurrent)
    INCLUDE (CustomerSK, Contract, PaymentMethod);
GO

-- ---------------------------------------------------------
-- dw.dim_product_bundle
-- Service / product combinations (phone + internet tiers)
-- ---------------------------------------------------------
IF OBJECT_ID('dw.dim_product_bundle', 'U') IS NOT NULL
    DROP TABLE dw.dim_product_bundle;
GO

CREATE TABLE dw.dim_product_bundle (
    ProductBundleKey    INT             NOT NULL IDENTITY(1,1),
    BundleName          NVARCHAR(100)   NOT NULL,
    PhoneService        BIT             NOT NULL DEFAULT 0,
    MultipleLines       BIT             NOT NULL DEFAULT 0,
    InternetService     NVARCHAR(20)    NULL,   -- DSL / Fiber optic / No
    OnlineSecurity      BIT             NOT NULL DEFAULT 0,
    OnlineBackup        BIT             NOT NULL DEFAULT 0,
    DeviceProtection    BIT             NOT NULL DEFAULT 0,
    TechSupport         BIT             NOT NULL DEFAULT 0,
    StreamingTV         BIT             NOT NULL DEFAULT 0,
    StreamingMovies     BIT             NOT NULL DEFAULT 0,
    ServiceCount        AS (
        CAST(PhoneService AS INT) + CAST(MultipleLines AS INT)
        + CAST(OnlineSecurity AS INT) + CAST(OnlineBackup AS INT)
        + CAST(DeviceProtection AS INT) + CAST(TechSupport AS INT)
        + CAST(StreamingTV AS INT) + CAST(StreamingMovies AS INT)
    ) PERSISTED,
    CONSTRAINT PK_dim_product_bundle PRIMARY KEY CLUSTERED (ProductBundleKey)
);
GO
