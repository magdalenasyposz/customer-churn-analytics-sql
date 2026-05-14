-- ============================================================
-- 01_cohort_analysis.sql
-- Acquisition cohort retention and revenue heatmap.
-- Run against dw.vw_cohort_retention (or inline CTE version).
--
-- Output: retention % by cohort x months-since-acquisition
-- Author : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---- 1.1  Retention table (long format) ----
SELECT
    CohortYearMonth,
    CohortSize,
    MonthsSinceAcquisition,
    ActiveCount,
    RetentionPct
FROM dw.vw_cohort_retention
ORDER BY CohortYearMonth, MonthsSinceAcquisition;
GO

-- ---- 1.2  Pivot: cohorts as rows, months 0-12 as columns ----
SELECT *
FROM (
    SELECT
        CohortYearMonth,
        MonthsSinceAcquisition,
        RetentionPct
    FROM dw.vw_cohort_retention
    WHERE MonthsSinceAcquisition BETWEEN 0 AND 12
) src
PIVOT (
    MAX(RetentionPct)
    FOR MonthsSinceAcquisition IN ([0],[1],[2],[3],[4],[5],[6],[7],[8],[9],[10],[11],[12])
) pvt
ORDER BY CohortYearMonth;
GO

-- ---- 1.3  Average retention curve across all cohorts ----
SELECT
    MonthsSinceAcquisition,
    ROUND(AVG(RetentionPct), 1)         AS AvgRetentionPct,
    ROUND(MIN(RetentionPct), 1)         AS MinRetentionPct,
    ROUND(MAX(RetentionPct), 1)         AS MaxRetentionPct,
    -- confidence band (1 std dev)
    ROUND(STDEV(RetentionPct), 1)       AS StdDevRetentionPct
FROM dw.vw_cohort_retention
WHERE MonthsSinceAcquisition BETWEEN 0 AND 24
GROUP BY MonthsSinceAcquisition
ORDER BY MonthsSinceAcquisition;
GO

-- ---- 1.4  First-month churn: customers who left in month 1 ----
WITH first_month_churn AS (
    SELECT
        CohortYearMonth,
        CohortSize,
        MAX(CASE WHEN MonthsSinceAcquisition = 0 THEN ActiveCount END) AS M0,
        MAX(CASE WHEN MonthsSinceAcquisition = 1 THEN ActiveCount END) AS M1
    FROM dw.vw_cohort_retention
    GROUP BY CohortYearMonth, CohortSize
)
SELECT
    CohortYearMonth,
    CohortSize,
    M0 - ISNULL(M1, 0)                  AS ChurnedInMonth1,
    ROUND(
        CAST(M0 - ISNULL(M1,0) AS FLOAT) / NULLIF(M0,0) * 100, 1
    )                                   AS Month1ChurnRatePct
FROM first_month_churn
ORDER BY CohortYearMonth;
GO
