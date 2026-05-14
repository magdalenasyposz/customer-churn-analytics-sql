-- ============================================================
-- 04_revenue_impact_analysis.sql
-- Revenue leakage, CLV-based prioritisation, and
-- retention ROI estimation for the business team.
--
-- Author : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---- 4.1  Monthly revenue trend + churn impact ----
SELECT
    YearMonth,
    MonthShort + ' ' + CAST(Year AS CHAR(4))    AS MonthLabel,
    MRR,
    ChurnedRevenue,
    ROUND(ChurnedRevenue / NULLIF(MRR, 0) * 100, 2) AS RevenueChurnPct,
    MRR_3MAvg,
    MoMRevenuGrowthPct
FROM dw.vw_monthly_revenue_kpis
ORDER BY YearMonth;
GO

-- ---- 4.2  CLV-ranked customers — top 20 at risk ----
SELECT TOP 20
    clv.CustomerID,
    clv.Contract,
    clv.ARPM,
    clv.CLV,
    clv.CLVSegment,
    clv.ChurnProbability,
    clv.RiskTier,
    -- potential revenue loss if they churn
    ROUND(clv.CLV * clv.ChurnProbability, 2)    AS ExpectedRevenueLoss
FROM dbo.fn_calculate_clv(0.25) clv
WHERE clv.RiskTier IN ('High', 'Critical')
ORDER BY ExpectedRevenueLoss DESC;
GO

-- ---- 4.3  Retention ROI by contract type ----
-- How much revenue would be saved by reducing churn 10%?
WITH churn_cost AS (
    SELECT
        Contract,
        COUNT(*)                                    AS ChurnedCustomers,
        ROUND(AVG(TotalRevenueAtChurn), 2)          AS AvgLifetimeValue,
        ROUND(SUM(TotalRevenueAtChurn), 2)          AS TotalChurnRevenueLost
    FROM dw.fact_churn_events ce
    JOIN dw.dim_customer dc ON dc.CustomerSK = ce.CustomerSK
                            AND dc.IsCurrent  = 0
    GROUP BY dc.Contract
)
SELECT
    Contract,
    ChurnedCustomers,
    AvgLifetimeValue,
    TotalChurnRevenueLost,
    -- 10% churn reduction scenario
    ROUND(ChurnedCustomers * 0.10, 0)               AS CustomersRetainedWith10PctReduction,
    ROUND(TotalChurnRevenueLost * 0.10, 2)          AS RevenueRecoveredWith10PctReduction
FROM churn_cost
ORDER BY TotalChurnRevenueLost DESC;
GO

-- ---- 4.4  High-value churned customers (winback targets) ----
SELECT TOP 50
    dc.CustomerID,
    ce.TenureMonthsAtChurn,
    ce.ContractAtChurn,
    ce.TotalRevenueAtChurn,
    dd.FullDate                                     AS ChurnDate,
    DATEDIFF(DAY, dd.FullDate, CAST(SYSUTCDATETIME() AS DATE)) AS DaysSinceChurn
FROM dw.fact_churn_events ce
JOIN dw.dim_customer dc ON dc.CustomerSK = ce.CustomerSK
JOIN dw.dim_date     dd ON dd.DateKey    = ce.ChurnDateKey
WHERE ce.TotalRevenueAtChurn >= 1000
  AND DATEDIFF(DAY, dd.FullDate, CAST(SYSUTCDATETIME() AS DATE)) <= 180
ORDER BY ce.TotalRevenueAtChurn DESC;
GO
