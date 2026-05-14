"""
generate_sample_data.py
Generates realistic sample CSV files that match the staging table schemas.
Based on the distribution of the IBM Telco Customer Churn dataset.

Output files (written to data/generated/):
  - telco_customers.csv
  - telco_usage_monthly.csv
  - telco_support_tickets.csv
  - telco_payments.csv

Usage:
    python data/generate_sample_data.py --customers 5000 --seed 42
"""

from __future__ import annotations

import argparse
import os
import random
import uuid
from datetime import date, timedelta

import numpy as np
import pandas as pd

OUTPUT_DIR = os.path.join(os.path.dirname(__file__), "generated")


def generate_customers(n: int, rng: np.random.Generator) -> pd.DataFrame:
    contract_opts  = ["Month-to-month", "One year", "Two year"]
    contract_probs = [0.55, 0.24, 0.21]
    payment_opts   = [
        "Electronic check", "Mailed check",
        "Bank transfer (automatic)", "Credit card (automatic)"
    ]
    internet_opts  = ["DSL", "Fiber optic", "No"]

    contracts = rng.choice(contract_opts, n, p=contract_probs)
    tenure    = np.where(
        contracts == "Month-to-month",
        rng.integers(1, 30, n),
        np.where(contracts == "One year", rng.integers(12, 50, n), rng.integers(24, 72, n))
    )
    monthly_charges = np.round(rng.uniform(18, 120, n), 2)
    total_charges   = np.round(monthly_charges * tenure + rng.uniform(-20, 20, n), 2)
    total_charges   = np.maximum(total_charges, 0)

    # churn: higher for month-to-month, lower for long tenure
    churn_prob = np.where(contracts == "Month-to-month", 0.42,
                 np.where(contracts == "One year",       0.11, 0.03))
    churn      = rng.random(n) < churn_prob

    df = pd.DataFrame({
        "CustomerID":       [f"C{str(i).zfill(7)}" for i in range(1, n + 1)],
        "Gender":           rng.choice(["Male", "Female"], n),
        "SeniorCitizen":    rng.choice([0, 1], n, p=[0.84, 0.16]),
        "Partner":          rng.choice(["Yes", "No"], n, p=[0.48, 0.52]),
        "Dependents":       rng.choice(["Yes", "No"], n, p=[0.30, 0.70]),
        "TenureMonths":     tenure,
        "PhoneService":     rng.choice(["Yes", "No"], n, p=[0.90, 0.10]),
        "MultipleLines":    rng.choice(["Yes", "No", "No phone service"], n, p=[0.42, 0.48, 0.10]),
        "InternetService":  rng.choice(internet_opts, n, p=[0.34, 0.44, 0.22]),
        "OnlineSecurity":   rng.choice(["Yes", "No", "No internet service"], n, p=[0.29, 0.50, 0.21]),
        "OnlineBackup":     rng.choice(["Yes", "No", "No internet service"], n, p=[0.34, 0.44, 0.22]),
        "DeviceProtection": rng.choice(["Yes", "No", "No internet service"], n, p=[0.34, 0.44, 0.22]),
        "TechSupport":      rng.choice(["Yes", "No", "No internet service"], n, p=[0.29, 0.49, 0.22]),
        "StreamingTV":      rng.choice(["Yes", "No", "No internet service"], n, p=[0.38, 0.40, 0.22]),
        "StreamingMovies":  rng.choice(["Yes", "No", "No internet service"], n, p=[0.39, 0.39, 0.22]),
        "Contract":         contracts,
        "PaperlessBilling": rng.choice(["Yes", "No"], n, p=[0.59, 0.41]),
        "PaymentMethod":    rng.choice(payment_opts, n, p=[0.34, 0.23, 0.22, 0.21]),
        "MonthlyCharges":   monthly_charges,
        "TotalCharges":     [str(v) if rng.random() > 0.002 else "" for v in total_charges],
        "Churn":            ["Yes" if c else "No" for c in churn],
    })
    return df


def generate_usage(customers: pd.DataFrame, rng: np.random.Generator) -> pd.DataFrame:
    rows = []
    base_date = date(2022, 1, 1)
    for _, row in customers.iterrows():
        months = min(int(row["TenureMonths"]), 24)
        for m in range(months):
            month_date = base_date + timedelta(days=30 * m)
            rows.append({
                "CustomerID":       row["CustomerID"],
                "UsageYearMonth":   month_date.strftime("%Y-%m"),
                "DataUsageGB":      round(max(0, rng.normal(15, 8)), 2),
                "VoiceMinutes":     max(0, int(rng.normal(200, 100))),
                "SMSCount":         max(0, int(rng.normal(50, 30))),
                "InternationalCalls": max(0, int(rng.poisson(1))),
                "OverageFees":      round(max(0, rng.exponential(3)), 2),
            })
    return pd.DataFrame(rows)


def generate_tickets(customers: pd.DataFrame, rng: np.random.Generator) -> pd.DataFrame:
    rows = []
    categories = ["Billing", "Technical", "Service", "Other"]
    priorities  = ["Low", "Medium", "High", "Critical"]
    base        = date(2022, 1, 1)

    for _, row in customers.iterrows():
        n_tickets = rng.poisson(1.5) if row["Churn"] == "Yes" else rng.poisson(0.5)
        for _ in range(n_tickets):
            opened   = base + timedelta(days=int(rng.integers(0, 730)))
            resolved = opened + timedelta(days=int(rng.integers(1, 14)))
            rows.append({
                "TicketID":          f"TKT-{uuid.uuid4().hex[:8].upper()}",
                "CustomerID":        row["CustomerID"],
                "OpenedDate":        opened.strftime("%Y-%m-%d"),
                "ClosedDate":        resolved.strftime("%Y-%m-%d"),
                "Category":          rng.choice(categories, p=[0.35, 0.35, 0.20, 0.10]),
                "Priority":          rng.choice(priorities, p=[0.40, 0.35, 0.20, 0.05]),
                "ResolutionStatus":  rng.choice(["Resolved", "Unresolved", "Escalated"],
                                                p=[0.75, 0.15, 0.10]),
                "SatisfactionScore": rng.integers(1, 6) if rng.random() > 0.1 else None,
            })
    return pd.DataFrame(rows)


def generate_payments(customers: pd.DataFrame, rng: np.random.Generator) -> pd.DataFrame:
    rows = []
    base = date(2022, 1, 1)

    for _, row in customers.iterrows():
        months = min(int(row["TenureMonths"]), 24)
        charge = float(row["MonthlyCharges"])
        for m in range(months):
            pay_date = base + timedelta(days=30 * m + rng.integers(0, 5))
            late     = rng.random() < (0.15 if row["Churn"] == "Yes" else 0.05)
            days_late = int(rng.integers(1, 20)) if late else 0
            rows.append({
                "PaymentID":    f"PAY-{uuid.uuid4().hex[:10].upper()}",
                "CustomerID":   row["CustomerID"],
                "PaymentDate":  pay_date.strftime("%Y-%m-%d"),
                "Amount":       round(charge + rng.normal(0, 2), 2),
                "PaymentMethod": row["PaymentMethod"],
                "Status":       "Late" if late else "Paid",
                "DaysLate":     days_late,
            })
    return pd.DataFrame(rows)


def main(n_customers: int, seed: int) -> None:
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    rng = np.random.default_rng(seed)

    print(f"Generating {n_customers:,} customers…")
    customers = generate_customers(n_customers, rng)
    customers.to_csv(os.path.join(OUTPUT_DIR, "telco_customers.csv"), index=False)
    print(f"  customers:  {len(customers):,} rows")

    usage = generate_usage(customers, rng)
    usage.to_csv(os.path.join(OUTPUT_DIR, "telco_usage_monthly.csv"), index=False)
    print(f"  usage:      {len(usage):,} rows")

    tickets = generate_tickets(customers, rng)
    tickets.to_csv(os.path.join(OUTPUT_DIR, "telco_support_tickets.csv"), index=False)
    print(f"  tickets:    {len(tickets):,} rows")

    payments = generate_payments(customers, rng)
    payments.to_csv(os.path.join(OUTPUT_DIR, "telco_payments.csv"), index=False)
    print(f"  payments:   {len(payments):,} rows")

    print(f"\nFiles written to {OUTPUT_DIR}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--customers", type=int, default=5000)
    parser.add_argument("--seed",      type=int, default=42)
    args = parser.parse_args()
    main(args.customers, args.seed)
