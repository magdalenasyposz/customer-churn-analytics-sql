-- ============================================================
-- vw_customer_360.sql
-- Single-row-per-customer 360° view combining dimensions,
-- lifetime metrics, and latest prediction.
-- Used by BI dashboards and ad-hoc analysis.
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER VIEW dw.vw_customer_360 AS

WITH latest_prediction AS (
    SELECT
        CustomerID,
        ChurnProbability,
        PredictedChurn,
        RiskTier,
        ROW_NUMBER() OVER (PARTITION BY CustomerID ORDER BY PredictionDate DESC) AS rn
    FROM ml.churn_predictions
),

lifetime_revenue AS (
    SELECT
        f.CustomerSK,
        SUM(f.TotalMonthRevenue)    AS LifetimeRevenue,
        MAX(f.MonthlyCharges)       AS PeakMonthlyCharge,
        MIN(f.MonthlyCharges)       AS MinMonthlyCharge,
        COUNT(DISTINCT f.DateKey)   AS ActiveMonths
    FROM dw.fact_monthly_usage f
    GROUP BY f.CustomerSK
),

support_summary AS (
    SELECT
        CustomerSK,
        COUNT(*)                                                    AS TotalTickets,
        AVG(CAST(DaysToResolve AS FLOAT))                          AS AvgResolutionDays,
        SUM(CASE WHEN Priority IN ('High','Critical') THEN 1 ELSE 0 END) AS HighPriorityTickets
    FROM dw.fact_support_tickets
    GROUP BY CustomerSK
)

SELECT
    -- identity
    dc.CustomerID,
    dc.CustomerSK,
    -- demographics
    dc.Gender,
    dc.IsSeniorCitizen,
    dc.HasPartner,
    dc.HasDependents,
    -- contract
    dc.Contract,
    dc.PaperlessBilling,
    dc.PaymentMethod,
    dc.ValidFrom                        AS CustomerSince,
    -- tenure
    mf.TenureMonths,
    CASE
        WHEN mf.TenureMonths <= 12  THEN '0-12 months'
        WHEN mf.TenureMonths <= 24  THEN '13-24 months'
        WHEN mf.TenureMonths <= 48  THEN '25-48 months'
        ELSE                             '48+ months'
    END                                 AS TenureBand,
    -- financials
    mf.MonthlyCharges,
    mf.TotalCharges,
    lr.LifetimeRevenue,
    lr.ActiveMonths,
    -- support
    ISNULL(ss.TotalTickets, 0)          AS TotalSupportTickets,
    ss.AvgResolutionDays,
    ISNULL(ss.HighPriorityTickets, 0)   AS HighPriorityTickets,
    -- churn status
    CASE WHEN ce.CustomerSK IS NOT NULL THEN 1 ELSE 0 END AS HasChurned,
    ce.TenureMonthsAtChurn,
    -- prediction
    lp.ChurnProbability,
    lp.RiskTier,
    lp.PredictedChurn
FROM dw.dim_customer dc
JOIN ml.customer_features   mf ON mf.CustomerID = dc.CustomerID
                               AND mf.SnapshotDate = (
                                   SELECT MAX(SnapshotDate) FROM ml.customer_features
                               )
LEFT JOIN lifetime_revenue  lr  ON lr.CustomerSK = dc.CustomerSK
LEFT JOIN support_summary   ss  ON ss.CustomerSK = dc.CustomerSK
LEFT JOIN dw.fact_churn_events ce ON ce.CustomerSK = dc.CustomerSK
LEFT JOIN latest_prediction lp  ON lp.CustomerID = dc.CustomerID AND lp.rn = 1
WHERE dc.IsCurrent = 1;
GO
