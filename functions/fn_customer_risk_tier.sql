-- ============================================================
-- fn_customer_risk_tier.sql
-- Scalar function: maps churn probability to a risk tier label.
-- Used in stored procedures and ad-hoc queries.
--
-- Usage:
--   SELECT dbo.fn_customer_risk_tier(0.72)  -- returns 'High'
--
-- Author   : magdalenasyposz
-- ============================================================

USE ChurnAnalyticsDW;
GO

CREATE OR ALTER FUNCTION dbo.fn_customer_risk_tier (
    @ChurnProbability DECIMAL(8,6)
)
RETURNS NVARCHAR(10)
WITH SCHEMABINDING
AS
BEGIN
    RETURN CASE
        WHEN @ChurnProbability >= 0.80 THEN 'Critical'
        WHEN @ChurnProbability >= 0.60 THEN 'High'
        WHEN @ChurnProbability >= 0.35 THEN 'Medium'
        ELSE                                'Low'
    END;
END;
GO
