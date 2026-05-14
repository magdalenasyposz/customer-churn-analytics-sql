# Data Dictionary

## Schemas

| Schema    | Purpose |
|-----------|---------|
| `staging` | Raw data landing zone — mirrors source system exports |
| `dw`      | Dimensional model (star schema) — cleaned, integrated, historised |
| `ml`      | ML-ready wide feature store and prediction results |
| `audit`   | ETL run logs and data quality check results |

---

## staging.customers_raw

| Column | Type | Description |
|--------|------|-------------|
| CustomerID | NVARCHAR(20) | Source system customer identifier |
| Gender | NVARCHAR(10) | Male / Female |
| SeniorCitizen | TINYINT | 0 = No, 1 = Yes |
| Partner | NVARCHAR(5) | Yes / No |
| Dependents | NVARCHAR(5) | Yes / No |
| TenureMonths | INT | Months as a customer at time of export |
| Contract | NVARCHAR(20) | Month-to-month / One year / Two year |
| MonthlyCharges | DECIMAL(10,2) | Current monthly bill amount |
| TotalCharges | NVARCHAR(20) | Lifetime charges (loaded as text; blanks for new customers) |
| Churn | NVARCHAR(5) | Target variable: Yes / No |

---

## dw.dim_customer (SCD Type 2)

| Column | Type | Description |
|--------|------|-------------|
| CustomerSK | INT | Surrogate key (warehouse-generated) |
| CustomerID | NVARCHAR(20) | Business / natural key |
| IsSeniorCitizen | BIT | Demographic flag |
| Contract | NVARCHAR(20) | Contract type at this version |
| ValidFrom | DATE | Date this version became active |
| ValidTo | DATE | Date this version was superseded (NULL = current) |
| IsCurrent | BIT | 1 = active version |

**SCD2 note**: when `Contract` or `PaymentMethod` changes, the old row is expired (`ValidTo = today`, `IsCurrent = 0`) and a new row is inserted.

---

## ml.customer_features

One row per customer per snapshot date. This is the interface between SQL and the Python ML model.

| Column | Group | Description |
|--------|-------|-------------|
| TenureMonths | Contract | Months as customer |
| MonthlyCharges | Financial | Current monthly bill |
| ServiceCount | Product | Number of active add-on services (computed) |
| Avg3MDataUsageGB | Usage | 3-month rolling average data usage |
| LatePaymentCount | Payment | Number of late payments (lifetime) |
| TicketsLast6Months | Support | Support tickets in last 6 months |
| AvgSatisfactionScore | Support | Average CSAT score 1–5 |
| MoMChargeChangePct | Trend | Month-over-month charge change % |
| ChurnLabel | Target | 1 = churned, 0 = active (used for training) |

---

## ml.churn_predictions

| Column | Description |
|--------|-------------|
| ChurnProbability | Model-estimated probability of churn (0–1) |
| PredictedChurn | Binary flag: 1 if probability ≥ 0.50 |
| RiskTier | Low / Medium / High / Critical (see `fn_customer_risk_tier`) |
| TopFeature1-3 | Most influential features from feature importance |

---

## Key Business Metrics

| Metric | Definition |
|--------|-----------|
| **MRR** | Monthly Recurring Revenue = Σ MonthlyCharges |
| **ARPU** | Average Revenue Per User = MRR / ActiveCustomers |
| **Churn Rate** | ChurnedCustomers / ActiveCustomers × 100 |
| **CLV** | Customer Lifetime Value = ARPM × (1 / ChurnRate) × GrossMargin |
| **Retention** | % of a cohort still active N months after acquisition |
