"""
extract_ml_features.py
Pulls the latest snapshot from ml.customer_features,
applies preprocessing, and returns a train/test split
ready for scikit-learn.

Typical usage:
    from python.extract_ml_features import load_features
    X_train, X_test, y_train, y_test = load_features(test_size=0.2)
"""

from __future__ import annotations

import pandas as pd
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.compose import ColumnTransformer
from sklearn.preprocessing import StandardScaler, OneHotEncoder
from sklearn.impute import SimpleImputer

from db_connection import get_engine

CATEGORICAL_FEATURES = [
    "Contract",
    "PaymentMethod",
    "InternetServiceType",
]

NUMERIC_FEATURES = [
    "TenureMonths",
    "MonthlyCharges",
    "TotalCharges",
    "ServiceCount",
    "Avg3MDataUsageGB",
    "Avg3MVoiceMinutes",
    "Avg3MOverageFees",
    "LatePaymentCount",
    "AvgDaysLate",
    "LastPaymentDaysAgo",
    "TicketsLast6Months",
    "AvgSatisfactionScore",
    "UnresolvedTickets",
    "MoMChargeChangePct",
]

BINARY_FEATURES = [
    "IsSeniorCitizen",
    "HasPartner",
    "HasDependents",
    "PaperlessBilling",
    "HasPhoneService",
    "HasStreamingServices",
]

TARGET = "ChurnLabel"


def fetch_features(snapshot_date: str | None = None) -> pd.DataFrame:
    """Load feature snapshot from SQL Server into a DataFrame."""
    engine = get_engine()

    date_filter = (
        f"WHERE SnapshotDate = '{snapshot_date}'"
        if snapshot_date
        else "WHERE SnapshotDate = (SELECT MAX(SnapshotDate) FROM ml.customer_features)"
    )

    query = f"""
        SELECT
            CustomerID,
            SnapshotDate,
            {', '.join(NUMERIC_FEATURES + BINARY_FEATURES + CATEGORICAL_FEATURES)},
            {TARGET}
        FROM ml.customer_features
        {date_filter}
    """

    df = pd.read_sql(query, engine)
    print(f"Loaded {len(df):,} rows | Churn rate: {df[TARGET].mean():.2%}")
    return df


def build_preprocessor() -> ColumnTransformer:
    """Returns a fitted-ready sklearn ColumnTransformer."""
    numeric_pipeline = Pipeline([
        ("imputer", SimpleImputer(strategy="median")),
        ("scaler",  StandardScaler()),
    ])
    categorical_pipeline = Pipeline([
        ("imputer", SimpleImputer(strategy="most_frequent")),
        ("encoder", OneHotEncoder(handle_unknown="ignore", sparse_output=False)),
    ])
    return ColumnTransformer(
        transformers=[
            ("num",  numeric_pipeline,     NUMERIC_FEATURES),
            ("bin",  "passthrough",        BINARY_FEATURES),
            ("cat",  categorical_pipeline, CATEGORICAL_FEATURES),
        ],
        remainder="drop",
    )


def load_features(
    snapshot_date: str | None = None,
    test_size: float = 0.20,
    random_state: int = 42,
) -> tuple[pd.DataFrame, pd.DataFrame, pd.Series, pd.Series]:
    """
    Returns (X_train, X_test, y_train, y_test) as DataFrames/Series.
    Preprocessing is NOT applied here — attach build_preprocessor()
    to your sklearn Pipeline instead.
    """
    df = fetch_features(snapshot_date)

    feature_cols = NUMERIC_FEATURES + BINARY_FEATURES + CATEGORICAL_FEATURES
    X = df[feature_cols].copy()
    y = df[TARGET].astype(int)

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=test_size, random_state=random_state, stratify=y
    )
    print(
        f"Train: {len(X_train):,} rows | Test: {len(X_test):,} rows | "
        f"Train churn rate: {y_train.mean():.2%}"
    )
    return X_train, X_test, y_train, y_test


if __name__ == "__main__":
    X_train, X_test, y_train, y_test = load_features()
    print(X_train.head())
