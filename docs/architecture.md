# Architecture

## Data Flow

```
Source Systems                ETL Layer                  Warehouse Layer
─────────────────    ────────────────────────    ──────────────────────────────
CRM / CRM export  →  staging.customers_raw   →  dw.dim_customer  (SCD Type 2)
Usage platform    →  staging.usage_monthly   →  dw.fact_monthly_usage
Billing system    →  staging.payments_raw    →  dw.fact_payments
Helpdesk system   →  staging.support_tickets →  dw.fact_support_tickets
                                              →  dw.fact_churn_events
                                              ↓
                                         ML Layer
                                   ──────────────────────
                                   ml.customer_features
                                         ↓
                                  Python / scikit-learn
                                         ↓
                                   ml.churn_predictions
                                         ↓
                                    BI / Reporting
                                   (views, analysis/)
```

## Schema Design

### Star Schema (dw)

```
                    ┌──────────────────┐
                    │   dim_date       │
                    │  (DateKey PK)    │
                    └────────┬─────────┘
                             │
┌──────────────────┐         │         ┌─────────────────────────┐
│   dim_customer   │         │         │   dim_product_bundle    │
│ (CustomerSK PK)  │         │         │  (ProductBundleKey PK)  │
│  SCD Type 2      │         │         └────────────┬────────────┘
└────────┬─────────┘         │                      │
         │                   ↓                      │
         └──────────► fact_monthly_usage ◄───────────┘
                      fact_payments
                      fact_support_tickets
                      fact_churn_events
```

## ETL Execution Order

```
1. staging load (BULK INSERT / ADF / Python)
       ↓
2. dw.dim_date  (populate_dim_date — idempotent)
       ↓
3. dw.dim_customer  (SCD Type 2 MERGE)
       ↓
4. dw.fact_monthly_usage  (MERGE — idempotent)
       ↓
5. dw.fact_payments  (MERGE)
       ↓
6. dw.fact_support_tickets  (MERGE)
       ↓
7. dw.fact_churn_events  (detect & insert)
       ↓
8. ml.customer_features  (usp_refresh_ml_features)
       ↓
9. audit.data_quality_results  (usp_data_quality_check)
```

Orchestrated by `dbo.usp_run_full_etl`.

## SCD Type 2 Logic

`dim_customer` tracks changes to `Contract`, `PaymentMethod`, and `PaperlessBilling`.

| Event | Action |
|-------|--------|
| New customer | INSERT with `ValidFrom = today`, `ValidTo = NULL`, `IsCurrent = 1` |
| Attribute changed | UPDATE old row: `ValidTo = today`, `IsCurrent = 0` → INSERT new row |
| No change | No action |

## Python ↔ SQL Interface

| Direction | File | Table |
|-----------|------|-------|
| SQL → Python | `extract_ml_features.py` | `ml.customer_features` |
| Python → SQL | `load_predictions.py`    | `ml.churn_predictions` |

The Python layer is intentionally thin — all feature engineering happens in SQL
(`usp_refresh_ml_features`), so features are consistent whether accessed from
Python or a BI tool directly.
