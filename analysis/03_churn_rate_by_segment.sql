-- ============================================================
-- 03_churn_rate_by_segment.sql
-- Churn rate breakdowns by key dimensions.
-- Useful for identifying high-risk segments for targeted
-- retention campaigns.
--
-- Author : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

-- ---- 3.1  Churn rate by contract type ----
SELECT
    Contract,
    COUNT(*)                                            AS TotalCustomers,
    SUM(CAST(HasChurned AS INT))                        AS ChurnedCount,
    ROUND(AVG(CAST(HasChurned AS FLOAT)) * 100, 2)     AS ChurnRatePct,
    ROUND(AVG(CASE WHEN HasChurned = 1
                   THEN TenureMonthsAtChurn END), 1)   AS AvgTenureAtChurn
FROM dw.vw_customer_360
GROUP BY Contract
ORDER BY ChurnRatePct DESC;
GO

-- ---- 3.2  Churn rate by payment method ----
SELECT
    PaymentMethod,
    COUNT(*)                                            AS TotalCustomers,
    SUM(CAST(HasChurned AS INT))                        AS ChurnedCount,
    ROUND(AVG(CAST(HasChurned AS FLOAT)) * 100, 2)     AS ChurnRatePct
FROM dw.vw_customer_360
GROUP BY PaymentMethod
ORDER BY ChurnRatePct DESC;
GO

-- ---- 3.3  Churn rate by tenure band ----
SELECT
    TenureBand,
    COUNT(*)                                            AS TotalCustomers,
    SUM(CAST(HasChurned AS INT))                        AS ChurnedCount,
    ROUND(AVG(CAST(HasChurned AS FLOAT)) * 100, 2)     AS ChurnRatePct,
    ROUND(AVG(MonthlyCharges), 2)                       AS AvgMonthlyCharge
FROM dw.vw_customer_360
GROUP BY TenureBand
ORDER BY
    CASE TenureBand
        WHEN '0-12 months'  THEN 1
        WHEN '13-24 months' THEN 2
        WHEN '25-48 months' THEN 3
        ELSE 4
    END;
GO

-- ---- 3.4  Revenue at risk by risk tier ----
SELECT
    RiskTier,
    COUNT(*)                                            AS CustomerCount,
    ROUND(SUM(MonthlyCharges), 2)                       AS TotalMRRAtRisk,
    ROUND(AVG(MonthlyCharges), 2)                       AS AvgMonthlyCharge,
    ROUND(AVG(ChurnProbability) * 100, 1)               AS AvgChurnProbabilityPct
FROM dw.vw_customer_360
WHERE PredictedChurn = 1
GROUP BY RiskTier
ORDER BY
    CASE RiskTier
        WHEN 'Critical' THEN 1
        WHEN 'High'     THEN 2
        WHEN 'Medium'   THEN 3
        ELSE 4
    END;
GO

-- ---- 3.5  Support ticket impact on churn ----
SELECT
    TicketBand,
    COUNT(*)                                            AS CustomerCount,
    ROUND(AVG(CAST(HasChurned AS FLOAT)) * 100, 2)     AS ChurnRatePct,
    ROUND(AVG(MonthlyCharges), 2)                       AS AvgMonthlyCharges
FROM (
    SELECT
        HasChurned,
        MonthlyCharges,
        CASE
            WHEN TotalSupportTickets = 0        THEN '0 tickets'
            WHEN TotalSupportTickets BETWEEN 1 AND 2 THEN '1-2 tickets'
            WHEN TotalSupportTickets BETWEEN 3 AND 5 THEN '3-5 tickets'
            ELSE                                     '6+ tickets'
        END AS TicketBand
    FROM dw.vw_customer_360
) t
GROUP BY TicketBand
ORDER BY ChurnRatePct DESC;
GO

-- ---- 3.6  Senior citizen vs. non-senior churn comparison ----
SELECT
    CASE IsSeniorCitizen WHEN 1 THEN 'Senior' ELSE 'Non-Senior' END AS CustomerType,
    COUNT(*)                                            AS TotalCustomers,
    SUM(CAST(HasChurned AS INT))                        AS ChurnedCount,
    ROUND(AVG(CAST(HasChurned AS FLOAT)) * 100, 2)     AS ChurnRatePct,
    ROUND(AVG(MonthlyCharges), 2)                       AS AvgMonthlyCharges,
    ROUND(AVG(CAST(TotalSupportTickets AS FLOAT)), 1)   AS AvgTickets
FROM dw.vw_customer_360
GROUP BY IsSeniorCitizen;
GO
