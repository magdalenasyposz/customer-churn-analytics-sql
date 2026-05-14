"""
Database connection factory for ChurnAnalyticsDW.
Reads credentials from environment variables or .env file.
Supports both pyodbc (raw) and SQLAlchemy (pandas) connections.
"""

import os
from urllib.parse import quote_plus

import pyodbc
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.engine import Engine

load_dotenv()


def _connection_string() -> str:
    server   = os.environ["DB_SERVER"]
    database = os.environ.get("DB_NAME", "ChurnAnalyticsDW")
    driver   = os.environ.get("DB_DRIVER", "ODBC Driver 18 for SQL Server")
    use_aad  = os.environ.get("DB_USE_AAD", "false").lower() == "true"

    if use_aad:
        return (
            f"DRIVER={{{driver}}};"
            f"SERVER={server};"
            f"DATABASE={database};"
            "Authentication=ActiveDirectoryInteractive;"
            "Encrypt=yes;TrustServerCertificate=no;"
        )

    username = os.environ["DB_USERNAME"]
    password = os.environ["DB_PASSWORD"]
    return (
        f"DRIVER={{{driver}}};"
        f"SERVER={server};"
        f"DATABASE={database};"
        f"UID={username};"
        f"PWD={password};"
        "Encrypt=yes;TrustServerCertificate=no;"
    )


def get_pyodbc_connection() -> pyodbc.Connection:
    """Raw pyodbc connection — use for stored procedure calls."""
    return pyodbc.connect(_connection_string(), autocommit=False)


def get_engine() -> Engine:
    """SQLAlchemy engine — use with pandas read_sql / to_sql."""
    conn_str = quote_plus(_connection_string())
    return create_engine(
        f"mssql+pyodbc:///?odbc_connect={conn_str}",
        fast_executemany=True,
    )


def test_connection() -> bool:
    try:
        engine = get_engine()
        with engine.connect() as conn:
            result = conn.execute(text("SELECT DB_NAME() AS db"))
            db_name = result.scalar()
        print(f"Connected to: {db_name}")
        return True
    except Exception as e:
        print(f"Connection failed: {e}")
        return False


if __name__ == "__main__":
    test_connection()
