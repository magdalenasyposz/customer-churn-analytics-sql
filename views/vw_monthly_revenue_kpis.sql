-- ============================================================
-- vw_monthly_revenue_kpis.sql
-- Monthly business KPIs: MRR, churn rate, new customers,
-- running totals, and MoM growth using window functions.
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER VIEW dw.vw_monthly_revenue_kpis AS

WITH monthly_base AS (
    SELECT
        dd.Year,
        dd.MonthNumber,
        dd.MonthShort,
        dd.QuarterName,
        -- MRR: sum of monthly charges
        SUM(f.MonthlyCharges)                       AS MRR,
        SUM(f.OverageFees)                          AS OverageRevenue,
        SUM(f.TotalMonthRevenue)                    AS TotalRevenue,
        COUNT(DISTINCT f.CustomerSK)                AS ActiveCustomers,
        -- average revenue per user
        AVG(f.MonthlyCharges)                       AS ARPU
    FROM dw.fact_monthly_usage f
    JOIN dw.dim_date dd ON dd.DateKey = f.DateKey
    GROUP BY dd.Year, dd.MonthNumber, dd.MonthShort, dd.QuarterName
),

new_customers AS (
    SELECT
        dd.Year,
        dd.MonthNumber,
        COUNT(*)                                    AS NewCustomers
    FROM dw.dim_customer dc
    JOIN dw.dim_date dd ON dd.FullDate = dc.ValidFrom
    WHERE dc.ValidFrom = (SELECT MIN(ValidFrom) FROM dw.dim_customer dc2 WHERE dc2.CustomerID = dc.CustomerID)
    GROUP BY dd.Year, dd.MonthNumber
),

churned_customers AS (
    SELECT
        dd.Year,
        dd.MonthNumber,
        COUNT(*)                                    AS ChurnedCustomers,
        SUM(ce.TotalRevenueAtChurn)                AS ChurnedRevenue
    FROM dw.fact_churn_events ce
    JOIN dw.dim_date dd ON dd.DateKey = ce.ChurnDateKey
    GROUP BY dd.Year, dd.MonthNumber
)

SELECT
    mb.Year,
    mb.MonthNumber,
    mb.MonthShort,
    mb.QuarterName,
    mb.Year * 100 + mb.MonthNumber          AS YearMonth,
    mb.MRR,
    mb.OverageRevenue,
    mb.TotalRevenue,
    mb.ActiveCustomers,
    ROUND(mb.ARPU, 2)                       AS ARPU,
    ISNULL(nc.NewCustomers, 0)              AS NewCustomers,
    ISNULL(cc.ChurnedCustomers, 0)          AS ChurnedCustomers,
    ISNULL(cc.ChurnedRevenue, 0)            AS ChurnedRevenue,
    -- churn rate %
    CASE WHEN mb.ActiveCustomers > 0
         THEN ROUND(CAST(ISNULL(cc.ChurnedCustomers,0) AS FLOAT)
                    / mb.ActiveCustomers * 100, 2)
         ELSE 0
    END                                     AS ChurnRatePct,
    -- running totals (window functions)
    SUM(mb.TotalRevenue) OVER (
        PARTITION BY mb.Year
        ORDER BY mb.MonthNumber
        ROWS UNBOUNDED PRECEDING
    )                                       AS YTDRevenue,
    SUM(ISNULL(cc.ChurnedCustomers,0)) OVER (
        ORDER BY mb.Year, mb.MonthNumber
        ROWS UNBOUNDED PRECEDING
    )                                       AS CumulativeChurnedCustomers,
    -- MoM revenue growth %
    LAG(mb.TotalRevenue, 1) OVER (
        ORDER BY mb.Year, mb.MonthNumber
    )                                       AS PrevMonthRevenue,
    CASE WHEN LAG(mb.TotalRevenue,1) OVER (ORDER BY mb.Year, mb.MonthNumber) > 0
         THEN ROUND(
             (mb.TotalRevenue - LAG(mb.TotalRevenue,1) OVER (ORDER BY mb.Year, mb.MonthNumber))
             / LAG(mb.TotalRevenue,1) OVER (ORDER BY mb.Year, mb.MonthNumber) * 100,
         2)
         ELSE NULL
    END                                     AS MoMRevenuGrowthPct,
    -- 3-month moving average MRR
    AVG(mb.MRR) OVER (
        ORDER BY mb.Year, mb.MonthNumber
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    )                                       AS MRR_3MAvg
FROM monthly_base mb
LEFT JOIN new_customers     nc ON nc.Year = mb.Year AND nc.MonthNumber = mb.MonthNumber
LEFT JOIN churned_customers cc ON cc.Year = mb.Year AND cc.MonthNumber = mb.MonthNumber;
GO
