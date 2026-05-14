-- ============================================================
-- fn_calculate_clv.sql
-- Table-valued function: estimates Customer Lifetime Value.
--
-- CLV formula used:
--   CLV = ARPM * (1 / ChurnRate) * GrossMarginPct
-- where ARPM = Average Revenue Per Month for that customer.
--
-- Returns one row per customer with CLV and supporting metrics.
--
-- Usage:
--   SELECT * FROM dbo.fn_calculate_clv(0.25) ORDER BY CLV DESC;
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER FUNCTION dbo.fn_calculate_clv (
    @GrossMarginPct DECIMAL(5,4)    -- e.g. 0.25 for 25%
)
RETURNS TABLE
AS
RETURN
(
    WITH customer_revenue AS (
        SELECT
            dc.CustomerID,
            dc.CustomerSK,
            dc.Contract,
            COUNT(DISTINCT f.DateKey)                           AS ActiveMonths,
            SUM(f.TotalMonthRevenue)                           AS TotalRevenue,
            AVG(f.TotalMonthRevenue)                           AS ARPM,
            STDEV(f.TotalMonthRevenue)                         AS RevenueStdDev
        FROM dw.fact_monthly_usage f
        JOIN dw.dim_customer dc ON dc.CustomerSK = f.CustomerSK
                                AND dc.IsCurrent  = 1
        GROUP BY dc.CustomerID, dc.CustomerSK, dc.Contract
    ),

    churn_probability AS (
        SELECT
            CustomerID,
            ChurnProbability,
            RiskTier
        FROM ml.churn_predictions p
        WHERE PredictionDate = (
            SELECT MAX(PredictionDate) FROM ml.churn_predictions p2
            WHERE p2.CustomerID = p.CustomerID
        )
    )

    SELECT
        cr.CustomerID,
        cr.Contract,
        cr.ActiveMonths,
        ROUND(cr.ARPM, 2)                               AS ARPM,
        ROUND(cr.TotalRevenue, 2)                       AS HistoricRevenue,
        ROUND(cr.RevenueStdDev, 2)                      AS RevenueVolatility,
        -- estimated monthly churn probability
        ISNULL(cp.ChurnProbability, 0.05)               AS ChurnProbability,
        cp.RiskTier,
        -- CLV = ARPM * expected remaining months * gross margin
        -- expected remaining months = 1 / monthly_churn_rate
        ROUND(
            cr.ARPM
            * (1.0 / NULLIF(ISNULL(cp.ChurnProbability, 0.05), 0))
            * @GrossMarginPct,
        2)                                              AS CLV,
        -- segment
        CASE
            WHEN cr.ARPM * (1.0 / NULLIF(ISNULL(cp.ChurnProbability,0.05),0)) * @GrossMarginPct >= 2000 THEN 'Platinum'
            WHEN cr.ARPM * (1.0 / NULLIF(ISNULL(cp.ChurnProbability,0.05),0)) * @GrossMarginPct >= 1000 THEN 'Gold'
            WHEN cr.ARPM * (1.0 / NULLIF(ISNULL(cp.ChurnProbability,0.05),0)) * @GrossMarginPct >= 500  THEN 'Silver'
            ELSE 'Bronze'
        END                                             AS CLVSegment
    FROM customer_revenue cr
    LEFT JOIN churn_probability cp ON cp.CustomerID = cr.CustomerID
);
GO
