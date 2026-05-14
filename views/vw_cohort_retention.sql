-- ============================================================
-- vw_cohort_retention.sql
-- Classic cohort retention analysis.
-- Customers grouped by acquisition month (cohort).
-- Shows what % of each cohort is still active N months later.
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER VIEW dw.vw_cohort_retention AS

WITH customer_cohort AS (
    -- Assign each customer to their acquisition cohort (first active month)
    SELECT
        dc.CustomerSK,
        dc.CustomerID,
        MIN(dd.Year * 100 + dd.MonthNumber)             AS CohortYearMonth,
        MIN(dd.FullDate)                                 AS CohortStartDate
    FROM dw.fact_monthly_usage f
    JOIN dw.dim_customer dc ON dc.CustomerSK = f.CustomerSK
    JOIN dw.dim_date     dd ON dd.DateKey     = f.DateKey
    GROUP BY dc.CustomerSK, dc.CustomerID
),

customer_activity AS (
    -- All months a customer was active
    SELECT
        f.CustomerSK,
        dd.Year * 100 + dd.MonthNumber                  AS ActivityYearMonth
    FROM dw.fact_monthly_usage f
    JOIN dw.dim_date dd ON dd.DateKey = f.DateKey
    GROUP BY f.CustomerSK, dd.Year, dd.MonthNumber
),

cohort_activity AS (
    SELECT
        cc.CohortYearMonth,
        ca.ActivityYearMonth,
        -- how many months since cohort started
        DATEDIFF(MONTH, cc.CohortStartDate,
            CAST(CAST(ca.ActivityYearMonth * 100 + 1 AS CHAR(8)) AS DATE))
                                                        AS MonthsSinceAcquisition,
        COUNT(DISTINCT ca.CustomerSK)                   AS ActiveCount
    FROM customer_cohort cc
    JOIN customer_activity ca ON ca.CustomerSK = cc.CustomerSK
    GROUP BY cc.CohortYearMonth, ca.ActivityYearMonth, cc.CohortStartDate
),

cohort_size AS (
    SELECT CohortYearMonth, COUNT(*) AS CohortSize
    FROM customer_cohort
    GROUP BY CohortYearMonth
)

SELECT
    ca.CohortYearMonth,
    cs.CohortSize,
    ca.MonthsSinceAcquisition,
    ca.ActiveCount,
    ROUND(
        CAST(ca.ActiveCount AS FLOAT) / cs.CohortSize * 100, 1
    )                                                   AS RetentionPct
FROM cohort_activity ca
JOIN cohort_size      cs ON cs.CohortYearMonth = ca.CohortYearMonth
WHERE ca.MonthsSinceAcquisition >= 0;
GO
