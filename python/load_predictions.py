"""
load_predictions.py
Writes model inference results back to ml.churn_predictions.
Called after training/scoring to close the ML loop in SQL.

Usage:
    python load_predictions.py --model-version v1.2 --snapshot-date 2024-06-01
"""

from __future__ import annotations

import argparse
from datetime import date

import numpy as np
import pandas as pd
from sqlalchemy import text

from db_connection import get_engine
from extract_ml_features import fetch_features, build_preprocessor, NUMERIC_FEATURES, BINARY_FEATURES, CATEGORICAL_FEATURES


RISK_THRESHOLDS = {
    "Critical": 0.80,
    "High":     0.60,
    "Medium":   0.35,
}


def probability_to_risk_tier(prob: float) -> str:
    if prob >= RISK_THRESHOLDS["Critical"]:
        return "Critical"
    if prob >= RISK_THRESHOLDS["High"]:
        return "High"
    if prob >= RISK_THRESHOLDS["Medium"]:
        return "Medium"
    return "Low"


def load_predictions(
    probabilities: np.ndarray,
    customer_ids: pd.Series,
    model_version: str,
    feature_importances: dict[str, float] | None = None,
    snapshot_date: date | None = None,
) -> int:
    """
    Upserts churn predictions into ml.churn_predictions.

    Parameters
    ----------
    probabilities     : 1-D array of churn probabilities (0–1), one per customer.
    customer_ids      : Series of CustomerID strings aligned with probabilities.
    model_version     : String identifier matching ml.model_registry.ModelVersion.
    feature_importances : Dict mapping feature name → importance score (optional).
    snapshot_date     : Prediction date; defaults to today.

    Returns
    -------
    Number of rows upserted.
    """
    pred_date = snapshot_date or date.today()
    engine    = get_engine()

    sorted_features = (
        sorted(feature_importances.items(), key=lambda x: x[1], reverse=True)
        if feature_importances else []
    )

    records = [
        {
            "CustomerID":       cid,
            "ModelVersion":     model_version,
            "PredictionDate":   pred_date,
            "ChurnProbability": round(float(p), 6),
            "PredictedChurn":   int(p >= 0.5),
            "RiskTier":         probability_to_risk_tier(p),
            "TopFeature1":      sorted_features[0][0] if len(sorted_features) > 0 else None,
            "TopFeature2":      sorted_features[1][0] if len(sorted_features) > 1 else None,
            "TopFeature3":      sorted_features[2][0] if len(sorted_features) > 2 else None,
        }
        for cid, p in zip(customer_ids, probabilities)
    ]

    df_preds = pd.DataFrame(records)

    with engine.begin() as conn:
        # Delete existing predictions for same model + date to allow re-runs
        conn.execute(
            text("""
                DELETE FROM ml.churn_predictions
                WHERE ModelVersion   = :model_version
                  AND PredictionDate = :pred_date
            """),
            {"model_version": model_version, "pred_date": str(pred_date)},
        )

        df_preds.to_sql(
            name="churn_predictions",
            schema="ml",
            con=conn,
            if_exists="append",
            index=False,
        )

    print(
        f"Upserted {len(df_preds):,} predictions | "
        f"Model: {model_version} | Date: {pred_date} | "
        f"High/Critical: {df_preds['RiskTier'].isin(['High','Critical']).sum():,}"
    )
    return len(df_preds)


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Load churn predictions to SQL Server")
    parser.add_argument("--model-version",  required=True)
    parser.add_argument("--snapshot-date",  default=None)
    return parser.parse_args()


if __name__ == "__main__":
    args = _parse_args()

    # Demo: load features, train a quick logistic regression, upload predictions
    from sklearn.linear_model import LogisticRegression
    from sklearn.pipeline import Pipeline

    df = fetch_features(args.snapshot_date)
    feature_cols = NUMERIC_FEATURES + BINARY_FEATURES + CATEGORICAL_FEATURES
    X = df[feature_cols]
    y = df["ChurnLabel"].astype(int)

    pipe = Pipeline([
        ("prep",   build_preprocessor()),
        ("model",  LogisticRegression(max_iter=500, random_state=42)),
    ])
    pipe.fit(X, y)
    probs = pipe.predict_proba(X)[:, 1]

    load_predictions(
        probabilities=probs,
        customer_ids=df["CustomerID"],
        model_version=args.model_version,
    )
