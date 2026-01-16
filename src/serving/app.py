# src/serving/app.py

import os
import pickle
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
from pathlib import Path

import mlflow
import pandas as pd
import xgboost as xgb
from fastapi import FastAPI, HTTPException
from prometheus_client import Counter, Histogram, make_asgi_app
from pydantic import BaseModel

from src.features.feature_engineering import FeatureEngineer


class ModelState:
    model: xgb.XGBClassifier | None = None
    feature_engineer: FeatureEngineer | None = None
    model_version: str | None = None
    model_source: str | None = None


state = ModelState()


def get_mlflow_tracking_uri() -> str:
    """Get MLflow tracking URI from environment."""
    return os.getenv("MLFLOW_TRACKING_URI", "http://mlflow.mlflow.svc.cluster.local:5000")


def load_model_from_mlflow() -> tuple[xgb.XGBClassifier, str, str]:
    """Load model from MLflow registry."""
    tracking_uri = get_mlflow_tracking_uri()
    mlflow.set_tracking_uri(tracking_uri)

    model_name = os.getenv("MODEL_NAME", "fraud-detection-model")
    model_stage = os.getenv("MODEL_STAGE", "Production")

    model_uri = f"models:/{model_name}/{model_stage}"
    print(f"Loading model from MLflow: {model_uri}")

    model = mlflow.sklearn.load_model(model_uri)

    # Get model version info
    client = mlflow.tracking.MlflowClient()
    versions = client.get_latest_versions(model_name, stages=[model_stage])

    if versions:
        version = versions[0].version
    else:
        version = "unknown"

    return model, version, "mlflow"


def load_model_from_local() -> tuple[xgb.XGBClassifier, str, str]:
    """Load model from local files (fallback)."""
    model_path = Path("models")

    with open(model_path / "model.pkl", "rb") as f:
        model = pickle.load(f)

    return model, "local", "local"


def load_feature_engineer_from_local() -> FeatureEngineer:
    """Load feature engineer from local files."""
    model_path = Path("models")

    with open(model_path / "feature_engineer.pkl", "rb") as f:
        feature_engineer = pickle.load(f)

    return feature_engineer


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None, None]:
    """Load model on startup, cleanup on shutdown."""
    use_mlflow = os.getenv("MLFLOW_ENABLED", "true").lower() == "true"

    if use_mlflow:
        try:
            model, version, source = load_model_from_mlflow()
            state.model = model
            state.model_version = version
            state.model_source = source
            print(f"Loaded model from MLflow (version: {version})")
        except Exception as e:
            print(f"Failed to load from MLflow: {e}")
            print("Falling back to local model...")
            model, version, source = load_model_from_local()
            state.model = model
            state.model_version = version
            state.model_source = source
    else:
        model, version, source = load_model_from_local()
        state.model = model
        state.model_version = version
        state.model_source = source
        print("Loaded model from local files")

    # Always load feature engineer from local (not versioned in MLflow)
    state.feature_engineer = load_feature_engineer_from_local()
    print("Loaded feature engineer")

    yield

    state.model = None
    state.feature_engineer = None
    state.model_version = None
    state.model_source = None


app = FastAPI(title="Fraud Detection API", version="1.0.0", lifespan=lifespan)

# Prometheus metrics
PREDICTION_COUNT = Counter(
    "fraud_predictions_total",
    "Total predictions",
    ["result"],
)
PREDICTION_LATENCY = Histogram(
    "fraud_prediction_latency_seconds",
    "Prediction latency",
)
MODEL_INFO = Counter(
    "model_info",
    "Model information",
    ["version", "source"],
)

metrics_app = make_asgi_app()
app.mount("/metrics", metrics_app)


class Transaction(BaseModel):
    """Input transaction schema."""

    V1: float
    V2: float
    V3: float
    V4: float
    V5: float
    V6: float
    V7: float
    V8: float
    V9: float
    V10: float
    V11: float
    V12: float
    V13: float
    V14: float
    V15: float
    V16: float
    V17: float
    V18: float
    V19: float
    V20: float
    V21: float
    V22: float
    V23: float
    V24: float
    V25: float
    V26: float
    V27: float
    V28: float
    Amount: float


class Prediction(BaseModel):
    """Output prediction schema."""

    is_fraud: bool
    fraud_probability: float


class ModelInfo(BaseModel):
    """Model information schema."""

    version: str
    source: str
    status: str


@app.get("/health")
async def health() -> dict:
    """Health check endpoint."""
    return {
        "status": "healthy",
        "model_loaded": state.model is not None,
        "model_version": state.model_version,
        "model_source": state.model_source,
    }


@app.get("/model/info", response_model=ModelInfo)
async def model_info() -> ModelInfo:
    """Get model information."""
    if state.model is None:
        raise HTTPException(status_code=503, detail="Model not loaded")

    return ModelInfo(
        version=state.model_version or "unknown",
        source=state.model_source or "unknown",
        status="loaded",
    )


@app.post("/predict", response_model=Prediction)
async def predict(transaction: Transaction) -> Prediction:
    """Make fraud prediction."""
    if state.model is None or state.feature_engineer is None:
        raise HTTPException(status_code=503, detail="Model not loaded")

    with PREDICTION_LATENCY.time():
        df = pd.DataFrame([transaction.model_dump()])
        df_processed = state.feature_engineer.transform(df)

        probability = state.model.predict_proba(df_processed)[0, 1]
        is_fraud = probability > 0.5

        PREDICTION_COUNT.labels(result="fraud" if is_fraud else "not_fraud").inc()

    return Prediction(is_fraud=is_fraud, fraud_probability=float(probability))


@app.post("/model/reload")
async def reload_model() -> dict:
    """Reload model from MLflow (for hot-swapping)."""
    try:
        model, version, source = load_model_from_mlflow()
        state.model = model
        state.model_version = version
        state.model_source = source

        return {
            "status": "reloaded",
            "version": version,
            "source": source,
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to reload model: {e}") from e
