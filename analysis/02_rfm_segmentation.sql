-- ============================================================
-- 02_rfm_segmentation.sql
-- RFM (Recency, Frequency, Monetary) customer segmentation.
--
-- Segments customers into quintiles on each dimension,
-- then labels them using standard RFM strategy taxonomy.
--
-- Author : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

WITH rfm_raw AS (
    SELECT
        dc.CustomerID,
        dc.CustomerSK,
        -- Recency: days since last payment
        DATEDIFF(DAY,
            MAX(CAST(CAST(fp.PaymentDateKey AS CHAR(8)) AS DATE)),
            CAST(SYSUTCDATETIME() AS DATE)
        )                                           AS RecencyDays,
        -- Frequency: number of payments (proxy for months active)
        COUNT(DISTINCT fp.PaymentDateKey)           AS FrequencyCount,
        -- Monetary: total lifetime spend
        SUM(fp.Amount)                              AS MonetaryTotal
    FROM dw.fact_payments fp
    JOIN dw.dim_customer dc ON dc.CustomerSK = fp.CustomerSK
                            AND dc.IsCurrent  = 1
    WHERE fp.Status = 'Paid'
    GROUP BY dc.CustomerID, dc.CustomerSK
),

rfm_scores AS (
    SELECT
        CustomerID,
        CustomerSK,
        RecencyDays,
        FrequencyCount,
        MonetaryTotal,
        -- Score 5 = best; for recency: lower days = better
        NTILE(5) OVER (ORDER BY RecencyDays DESC)   AS R_Score,
        NTILE(5) OVER (ORDER BY FrequencyCount ASC) AS F_Score,
        NTILE(5) OVER (ORDER BY MonetaryTotal ASC)  AS M_Score
    FROM rfm_raw
),

rfm_labelled AS (
    SELECT
        *,
        CAST(R_Score AS CHAR(1))
            + CAST(F_Score AS CHAR(1))
            + CAST(M_Score AS CHAR(1))              AS RFM_Cell,
        R_Score + F_Score + M_Score                 AS RFM_Total,
        CASE
            WHEN R_Score >= 4 AND F_Score >= 4 AND M_Score >= 4
                THEN 'Champions'
            WHEN R_Score >= 3 AND F_Score >= 3
                THEN 'Loyal Customers'
            WHEN R_Score >= 4 AND F_Score <= 2
                THEN 'Recent Customers'
            WHEN R_Score >= 3 AND F_Score >= 1 AND M_Score >= 3
                THEN 'Potential Loyalists'
            WHEN R_Score <= 2 AND F_Score >= 4 AND M_Score >= 4
                THEN 'At Risk'
            WHEN R_Score <= 2 AND F_Score >= 3
                THEN 'Cannot Lose Them'
            WHEN R_Score <= 2 AND F_Score <= 2 AND M_Score <= 2
                THEN 'Lost'
            WHEN R_Score = 3 AND F_Score <= 2
                THEN 'Hibernating'
            ELSE 'Needs Attention'
        END                                         AS RFM_Segment
    FROM rfm_scores
)

-- ---- 2.1  Full RFM table ----
SELECT
    CustomerID,
    RecencyDays,
    FrequencyCount,
    ROUND(MonetaryTotal, 2)     AS MonetaryTotal,
    R_Score, F_Score, M_Score,
    RFM_Cell,
    RFM_Total,
    RFM_Segment,
    -- percentile rank overall
    PERCENT_RANK() OVER (ORDER BY RFM_Total)    AS PercentileRank
FROM rfm_labelled
ORDER BY RFM_Total DESC;
GO

-- ---- 2.2  Segment summary ----
SELECT
    RFM_Segment,
    COUNT(*)                                    AS CustomerCount,
    ROUND(AVG(CAST(RecencyDays AS FLOAT)),1)    AS AvgRecencyDays,
    ROUND(AVG(CAST(FrequencyCount AS FLOAT)),1) AS AvgFrequency,
    ROUND(AVG(MonetaryTotal), 2)                AS AvgRevenue,
    ROUND(SUM(MonetaryTotal), 2)                AS TotalRevenue
FROM (
    SELECT CustomerID, RecencyDays, FrequencyCount, MonetaryTotal, RFM_Segment
    FROM rfm_labelled
) t
GROUP BY RFM_Segment
ORDER BY TotalRevenue DESC;
GO
