-- ============================================================
-- 02_populate_dim_date.sql
-- Recursive CTE date spine — populates dw.dim_date from
-- 2015-01-01 to 2030-12-31.  Run once (or re-run safely).
--
-- Technique: recursive CTE generates one row per day,
-- then a final INSERT enriches each date with calendar attrs.
--
-- Run order: ETL step 2  (one-time setup)
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

DECLARE @StartDate DATE = '2015-01-01';
DECLARE @EndDate   DATE = '2030-12-31';

-- Remove only dates outside current range, leave existing
DELETE FROM dw.dim_date
WHERE FullDate < @StartDate OR FullDate > @EndDate;

WITH DateCTE AS (
    SELECT @StartDate AS d
    UNION ALL
    SELECT DATEADD(DAY, 1, d)
    FROM   DateCTE
    WHERE  DATEADD(DAY, 1, d) <= @EndDate
)
INSERT INTO dw.dim_date (
    DateKey, FullDate,
    DayOfWeek, DayName,
    DayOfMonth, DayOfYear, WeekOfYear,
    MonthNumber, MonthName, MonthShort,
    Quarter, QuarterName,
    Year, IsWeekend
)
SELECT
    CAST(FORMAT(d, 'yyyyMMdd') AS INT)      AS DateKey,
    d                                        AS FullDate,
    DATEPART(WEEKDAY, d)                     AS DayOfWeek,
    DATENAME(WEEKDAY, d)                     AS DayName,
    DAY(d)                                   AS DayOfMonth,
    DATEPART(DAYOFYEAR, d)                   AS DayOfYear,
    DATEPART(ISO_WEEK, d)                    AS WeekOfYear,
    MONTH(d)                                 AS MonthNumber,
    DATENAME(MONTH, d)                       AS MonthName,
    LEFT(DATENAME(MONTH, d), 3)              AS MonthShort,
    DATEPART(QUARTER, d)                     AS Quarter,
    'Q' + CAST(DATEPART(QUARTER, d) AS CHAR(1)) AS QuarterName,
    YEAR(d)                                  AS Year,
    CASE WHEN DATEPART(WEEKDAY, d) IN (1,7) THEN 1 ELSE 0 END AS IsWeekend
FROM DateCTE
WHERE NOT EXISTS (
    SELECT 1 FROM dw.dim_date dd WHERE dd.FullDate = d
)
OPTION (MAXRECURSION 6000);

SELECT CONCAT('dim_date populated: ', COUNT(*), ' rows') AS Result
FROM dw.dim_date;
GO
