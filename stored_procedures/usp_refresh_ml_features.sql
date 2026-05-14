-- ============================================================
-- usp_refresh_ml_features.sql
-- Builds the wide ML feature table in ml.customer_features.
-- Runs after all fact tables are loaded.
--
-- Key techniques:
--   - Window functions for rolling averages and trends
--   - LAG() for month-over-month change calculation
--   - Conditional aggregation
--   - NTILE / PERCENT_RANK for relative positioning
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER PROCEDURE dbo.usp_refresh_ml_features
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @SnapshotDate DATE = CAST(SYSUTCDATETIME() AS DATE);

    -- Rolling 3-month window for usage aggregates
    DECLARE @3MStart DATE = DATEADD(MONTH, -3, @SnapshotDate);
    DECLARE @6MStart DATE = DATEADD(MONTH, -6, @SnapshotDate);

    -- -------------------------------------------------------
    -- Build the feature set in a single INSERT ... SELECT
    -- -------------------------------------------------------
    DELETE FROM ml.customer_features
    WHERE SnapshotDate = @SnapshotDate;

    WITH

    -- Current customer dimension attributes
    current_customers AS (
        SELECT
            dc.CustomerSK,
            dc.CustomerID,
            dc.IsSeniorCitizen,
            dc.HasPartner,
            dc.HasDependents,
            dc.Contract,
            dc.PaperlessBilling,
            dc.PaymentMethod
        FROM dw.dim_customer dc
        WHERE dc.IsCurrent = 1
    ),

    -- Tenure and total charges from staging (source of truth)
    tenure_charges AS (
        SELECT
            CustomerID,
            TenureMonths,
            MonthlyCharges,
            TRY_CAST(NULLIF(TRIM(TotalCharges), '') AS DECIMAL(12,2)) AS TotalCharges
        FROM staging.customers_raw
    ),

    -- Last 3-month usage averages
    usage_3m AS (
        SELECT
            f.CustomerSK,
            AVG(f.DataUsageGB)      AS Avg3MDataUsageGB,
            AVG(CAST(f.VoiceMinutes AS FLOAT)) AS Avg3MVoiceMinutes,
            AVG(f.OverageFees)      AS Avg3MOverageFees
        FROM dw.fact_monthly_usage f
        JOIN dw.dim_date dd ON dd.DateKey = f.DateKey
        WHERE dd.FullDate >= @3MStart
        GROUP BY f.CustomerSK
    ),

    -- Month-over-month charge change (last month vs. the month before)
    mom_charges AS (
        SELECT
            CustomerSK,
            MonthlyCharges                              AS CurrentMonthCharge,
            LAG(MonthlyCharges, 1) OVER (
                PARTITION BY CustomerSK
                ORDER BY DateKey
            )                                           AS PrevMonthCharge
        FROM dw.fact_monthly_usage
    ),

    mom_latest AS (
        SELECT
            CustomerSK,
            CASE WHEN PrevMonthCharge > 0
                 THEN (CurrentMonthCharge - PrevMonthCharge) / PrevMonthCharge
                 ELSE NULL
            END AS MoMChargeChangePct
        FROM (
            SELECT
                CustomerSK,
                CurrentMonthCharge,
                PrevMonthCharge,
                ROW_NUMBER() OVER (
                    PARTITION BY CustomerSK ORDER BY DateKey DESC
                ) AS rn
            FROM mom_charges
            WHERE PrevMonthCharge IS NOT NULL
        ) t
        WHERE rn = 1
    ),

    -- Payment behaviour
    payment_stats AS (
        SELECT
            fp.CustomerSK,
            SUM(CASE WHEN fp.IsLatePayment = 1 THEN 1 ELSE 0 END) AS LatePaymentCount,
            AVG(CAST(ISNULL(fp.DaysLate, 0) AS FLOAT))             AS AvgDaysLate,
            DATEDIFF(DAY,
                MAX(CAST(CAST(fp.PaymentDateKey AS CHAR(8)) AS DATE)),
                @SnapshotDate)                                       AS LastPaymentDaysAgo
        FROM dw.fact_payments fp
        GROUP BY fp.CustomerSK
    ),

    -- Support ticket signals
    support_stats AS (
        SELECT
            CustomerSK,
            SUM(CASE WHEN ResolutionStatus = 'Unresolved' THEN 1 ELSE 0 END) AS OpenTicketsCount,
            COUNT(*)                                                            AS TicketsLast6Months,
            AVG(CAST(SatisfactionScore AS FLOAT))                             AS AvgSatisfactionScore,
            SUM(CASE WHEN ResolutionStatus IN ('Unresolved','Escalated')
                     THEN 1 ELSE 0 END)                                       AS UnresolvedTickets
        FROM dw.fact_support_tickets fst
        JOIN dw.dim_date dd ON dd.DateKey = fst.OpenDateKey
        WHERE dd.FullDate >= @6MStart
        GROUP BY fst.CustomerSK
    ),

    -- Product bundle details
    product_details AS (
        SELECT
            f.CustomerSK,
            pb.ServiceCount,
            pb.PhoneService         AS HasPhoneService,
            pb.InternetService      AS InternetServiceType,
            CASE WHEN pb.StreamingTV = 1 OR pb.StreamingMovies = 1
                 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS HasStreamingServices
        FROM dw.fact_monthly_usage f
        JOIN dw.dim_product_bundle pb ON pb.ProductBundleKey = f.ProductBundleKey
        WHERE f.DateKey = (
            SELECT MAX(f2.DateKey)
            FROM dw.fact_monthly_usage f2
            WHERE f2.CustomerSK = f.CustomerSK
        )
    )

    INSERT INTO ml.customer_features (
        CustomerID, SnapshotDate,
        IsSeniorCitizen, HasPartner, HasDependents,
        Contract, TenureMonths, MonthlyCharges, TotalCharges,
        PaperlessBilling, PaymentMethod,
        ServiceCount, HasPhoneService, InternetServiceType, HasStreamingServices,
        Avg3MDataUsageGB, Avg3MVoiceMinutes, Avg3MOverageFees,
        LatePaymentCount, AvgDaysLate, LastPaymentDaysAgo,
        OpenTicketsCount, TicketsLast6Months, AvgSatisfactionScore, UnresolvedTickets,
        MoMChargeChangePct,
        ChurnLabel
    )
    SELECT
        cc.CustomerID,
        @SnapshotDate,
        cc.IsSeniorCitizen,
        cc.HasPartner,
        cc.HasDependents,
        cc.Contract,
        tc.TenureMonths,
        tc.MonthlyCharges,
        tc.TotalCharges,
        cc.PaperlessBilling,
        cc.PaymentMethod,
        pd.ServiceCount,
        pd.HasPhoneService,
        pd.InternetServiceType,
        pd.HasStreamingServices,
        u3.Avg3MDataUsageGB,
        u3.Avg3MVoiceMinutes,
        u3.Avg3MOverageFees,
        ISNULL(ps.LatePaymentCount, 0),
        ps.AvgDaysLate,
        ps.LastPaymentDaysAgo,
        ISNULL(ss.OpenTicketsCount, 0),
        ISNULL(ss.TicketsLast6Months, 0),
        ss.AvgSatisfactionScore,
        ISNULL(ss.UnresolvedTickets, 0),
        ml.MoMChargeChangePct,
        -- ChurnLabel from source fact table
        CASE WHEN ce.CustomerSK IS NOT NULL THEN CAST(1 AS BIT)
             ELSE CAST(0 AS BIT) END
    FROM current_customers cc
    JOIN tenure_charges     tc  ON tc.CustomerID  = cc.CustomerID
    LEFT JOIN usage_3m      u3  ON u3.CustomerSK  = cc.CustomerSK
    LEFT JOIN mom_latest    ml  ON ml.CustomerSK  = cc.CustomerSK
    LEFT JOIN payment_stats ps  ON ps.CustomerSK  = cc.CustomerSK
    LEFT JOIN support_stats ss  ON ss.CustomerSK  = cc.CustomerSK
    LEFT JOIN product_details pd ON pd.CustomerSK = cc.CustomerSK
    LEFT JOIN dw.fact_churn_events ce ON ce.CustomerSK = cc.CustomerSK;

    SELECT
        COUNT(*)                                    AS TotalFeatureRows,
        SUM(CAST(ChurnLabel AS INT))                AS ChurnCount,
        CAST(
            AVG(CAST(ChurnLabel AS FLOAT)) * 100
        AS DECIMAL(5,2))                            AS ChurnRatePct,
        @SnapshotDate                               AS SnapshotDate
    FROM ml.customer_features
    WHERE SnapshotDate = @SnapshotDate;

END;
GO
