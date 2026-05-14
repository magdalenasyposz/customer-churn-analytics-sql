# Telecom Customer Churn Analytics — Data Warehouse

![SQL Server](https://img.shields.io/badge/MS_SQL_Server-2019%2B-CC2927?logo=microsoftsqlserver&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11%2B-3776AB?logo=python&logoColor=white)
![scikit-learn](https://img.shields.io/badge/scikit--learn-1.4-F7931E?logo=scikit-learn&logoColor=white)
![Status](https://img.shields.io/badge/status-active-brightgreen)

End-to-end analytics data warehouse for telecom customer churn analysis.  
Covers the full data engineering and data science workflow: raw data ingestion → dimensional modelling → ETL → ML feature store → churn prediction.

---

## Project Overview

A telecom provider loses ~27% of its customers each year. This project builds the analytical infrastructure to:

- **Understand** churn patterns through cohort analysis, RFM segmentation, and revenue KPIs  
- **Predict** which customers are at risk using an ML feature store connected to Python / scikit-learn  
- **Act** by surfacing high-value at-risk customers with CLV estimates and revenue-at-risk calculations

The dataset is compatible with the [IBM Telco Customer Churn dataset](https://www.kaggle.com/datasets/blastchar/telco-customer-churn), extended with generated usage, payment, and support ticket tables.

---

## Architecture

```
Source Data                  Staging          Warehouse (Star Schema)
────────────────────         ──────────       ──────────────────────────────
CRM export (.csv)    ──────► customers_raw ─► dim_customer  (SCD Type 2)
Monthly usage        ──────► usage_monthly ─► fact_monthly_usage
Payment history      ──────► payments_raw  ─► fact_payments
Helpdesk tickets     ──────► support_raw   ─► fact_support_tickets
                                           ─► fact_churn_events
                                                      │
                                              ┌───────▼────────┐
                                              │  ML Feature    │
                                              │    Store       │
                                              │ (wide table)   │
                                              └───────┬────────┘
                                                      │
                                           Python / scikit-learn
                                                      │
                                              ┌───────▼────────┐
                                              │  Predictions   │
                                              │  + Risk Tiers  │
                                              └────────────────┘
```

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Database | Microsoft SQL Server 2019+ |
| ETL orchestration | Stored procedures + SQL Agent (or Azure Data Factory) |
| Feature engineering | T-SQL window functions, CTEs, MERGE |
| Dimensional modelling | Star schema with SCD Type 2 |
| ML integration | Python 3.11, SQLAlchemy, pandas, scikit-learn |
| Data generation | NumPy, faker-compatible generator |

---

## Repository Structure

```
.
├── schema/                    # DDL — run in order 01 → 06
│   ├── 01_create_schemas.sql
│   ├── 02_create_staging_tables.sql
│   ├── 03_create_dimension_tables.sql
│   ├── 04_create_fact_tables.sql
│   ├── 05_create_ml_tables.sql
│   └── 06_create_audit_tables.sql
│
├── etl/                       # ETL scripts (run via usp_run_full_etl)
│   ├── 01_load_staging.sql
│   ├── 02_populate_dim_date.sql
│   ├── 03_load_dim_customer_scd2.sql
│   ├── 04_load_fact_usage.sql
│   └── 05_detect_churn_events.sql
│
├── stored_procedures/         # Business logic and orchestration
│   ├── usp_run_full_etl.sql
│   ├── usp_refresh_ml_features.sql
│   └── usp_data_quality_check.sql
│
├── views/                     # Reporting and analytical views
│   ├── vw_customer_360.sql
│   ├── vw_monthly_revenue_kpis.sql
│   └── vw_cohort_retention.sql
│
├── functions/                 # Scalar and table-valued functions
│   ├── fn_calculate_clv.sql
│   └── fn_customer_risk_tier.sql
│
├── analysis/                  # Self-contained analytical queries
│   ├── 01_cohort_analysis.sql
│   ├── 02_rfm_segmentation.sql
│   ├── 03_churn_rate_by_segment.sql
│   └── 04_revenue_impact_analysis.sql
│
├── python/                    # Python ↔ SQL integration layer
│   ├── db_connection.py
│   ├── extract_ml_features.py
│   └── load_predictions.py
│
├── data/
│   └── generate_sample_data.py   # Generates realistic CSVs for testing
│
└── docs/
    ├── data_dictionary.md
    └── architecture.md
```

---

## Getting Started

### Prerequisites

- SQL Server 2019+ (or SQL Server 2022 / Azure SQL)
- ODBC Driver 18 for SQL Server
- Python 3.11+

### 1 — Database setup

Run the schema scripts in order against your SQL Server instance:

```sql
-- In SSMS or sqlcmd, run in order:
-- schema/01_create_schemas.sql
-- schema/02_create_staging_tables.sql
-- schema/03_create_dimension_tables.sql
-- schema/04_create_fact_tables.sql
-- schema/05_create_ml_tables.sql
-- schema/06_create_audit_tables.sql
```

### 2 — Generate sample data

```bash
cd data
python generate_sample_data.py --customers 5000 --seed 42
# Writes CSV files to data/generated/
```

### 3 — Configure connection

Create a `.env` file (never commit this):

```env
DB_SERVER=localhost\SQLEXPRESS
DB_NAME=ChurnAnalyticsDW
DB_USERNAME=your_username
DB_PASSWORD=your_password
```

### 4 — Load data and run ETL

```sql
-- Update file paths in etl/01_load_staging.sql, then:
EXEC dbo.usp_run_full_etl @Debug = 1;
```

### 5 — Python ML integration

```bash
pip install -r python/requirements.txt

# Extract features for modelling
python python/extract_ml_features.py

# Train and upload predictions
python python/load_predictions.py --model-version v1.0
```

---

## Key SQL Techniques Demonstrated

| Technique | Where |
|-----------|-------|
| **SCD Type 2** with `MERGE` | `etl/03_load_dim_customer_scd2.sql` |
| **Recursive CTE** date spine | `etl/02_populate_dim_date.sql` |
| **Window functions**: `LAG`, `LEAD`, `NTILE`, `PERCENT_RANK`, `SUM OVER` | `views/`, `analysis/` |
| **Cohort retention** pivot | `analysis/01_cohort_analysis.sql` |
| **RFM segmentation** with `NTILE` | `analysis/02_rfm_segmentation.sql` |
| **Table-valued function** (CLV) | `functions/fn_calculate_clv.sql` |
| **TRY/CATCH + transactions** | All stored procedures |
| **Computed persisted columns** | `fact_monthly_usage`, `fact_payments` |
| **Filtered index** | `ml.churn_predictions` |
| **Audit logging** | `audit.etl_run_log` |

---

## Sample Query Results

**Churn rate by contract type:**

| Contract | Customers | Churn Rate |
|----------|-----------|-----------|
| Month-to-month | 3,875 | 42.7% |
| One year | 1,473 | 11.3% |
| Two year | 1,695 | 2.8% |

**Top revenue at risk (Critical tier):**

| CustomerID | Monthly Charges | Churn Probability | CLV |
|------------|----------------|-------------------|-----|
| C0001234 | $109.00 | 91% | $1,450 |
| C0005678 | $99.65 | 88% | $1,238 |

---

## Author

**Magdalena Syposz**  
Data Scientist | [@magdalenasyposz](https://github.com/magdalenasyposz)

---

## License

MIT
