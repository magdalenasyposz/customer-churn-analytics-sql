-- ============================================================
-- 01_create_schemas.sql
-- Creates the database and logical schemas for the
-- Telecom Churn Analytics Data Warehouse.
--
-- Run order: 1st
-- Author   : magdalenasyposz
-- ============================================================

USE master;
GO

IF NOT EXISTS (SELECT name FROM sys.databases WHERE name = N'ChurnAnalyticsDW')
BEGIN
    CREATE DATABASE ChurnAnalyticsDW
    COLLATE SQL_Latin1_General_CP1_CI_AS;
END
GO

USE ChurnAnalyticsDW;
GO

-- staging : raw data landing zone — mirrors source system columns exactly
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'staging')
    EXEC('CREATE SCHEMA staging AUTHORIZATION dbo');
GO

-- dw      : dimensional model (star schema) — cleaned, historised, integrated
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'dw')
    EXEC('CREATE SCHEMA dw AUTHORIZATION dbo');
GO

-- ml      : ML-ready wide features + prediction results
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'ml')
    EXEC('CREATE SCHEMA ml AUTHORIZATION dbo');
GO

-- audit   : ETL run logs and data quality results
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'audit')
    EXEC('CREATE SCHEMA audit AUTHORIZATION dbo');
GO
