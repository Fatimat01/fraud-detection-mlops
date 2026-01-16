# src/training/train.py

import os
import pickle
from pathlib import Path

import mlflow
import mlflow.sklearn
import xgboost as xgb
import yaml
from sklearn.metrics import (
    accuracy_score,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)

from src.data.preprocessing import load_data, split_data
from src.features.feature_engineering import FeatureEngineer


def load_config(config_path: str = "configs/model_config.yaml") -> dict:
    """Load configuration from YAML file."""
    with open(config_path) as f:
        return yaml.safe_load(f)


def get_mlflow_tracking_uri() -> str:
    """Get MLflow tracking URI from environment or default."""
    return os.getenv("MLFLOW_TRACKING_URI", "http://mlflow.mlflow.svc.cluster.local:5000")


def train_model(config: dict) -> tuple[xgb.XGBClassifier, FeatureEngineer, dict]:
    """Train the fraud detection model."""
    # Load data
    df = load_data(config["data"]["source"])

    # Split data
    X_train, X_test, y_train, y_test = split_data(
        df=df,
        target_col=config["features"]["target"],
        test_size=config["data"]["test_size"],
        random_state=config["data"]["random_state"],
    )

    # Feature engineering
    feature_engineer = FeatureEngineer(scale_features=["Amount"])
    X_train_processed = feature_engineer.fit_transform(X_train)
    X_test_processed = feature_engineer.transform(X_test)

    # Train model
    model = xgb.XGBClassifier(**config["model"]["params"])
    model.fit(X_train_processed, y_train)

    # Evaluate
    y_pred = model.predict(X_test_processed)
    y_pred_proba = model.predict_proba(X_test_processed)[:, 1]

    metrics = {
        "accuracy": accuracy_score(y_test, y_pred),
        "precision": precision_score(y_test, y_pred),
        "recall": recall_score(y_test, y_pred),
        "f1": f1_score(y_test, y_pred),
        "roc_auc": roc_auc_score(y_test, y_pred_proba),
    }

    return model, feature_engineer, metrics


def save_artifacts(
    model: xgb.XGBClassifier,
    feature_engineer: FeatureEngineer,
    output_dir: str = "models",
) -> None:
    """Save model and feature engineer locally."""
    output_path = Path(output_dir)
    output_path.mkdir(exist_ok=True)

    with open(output_path / "model.pkl", "wb") as f:
        pickle.dump(model, f)

    with open(output_path / "feature_engineer.pkl", "wb") as f:
        pickle.dump(feature_engineer, f)


def train_with_mlflow(config_path: str = "configs/model_config.yaml") -> None:
    """Train model with MLflow tracking."""
    config = load_config(config_path)

    # Configure MLflow
    tracking_uri = get_mlflow_tracking_uri()
    mlflow.set_tracking_uri(tracking_uri)
    mlflow.set_experiment(config["training"]["experiment_name"])

    print(f"MLflow tracking URI: {tracking_uri}")
    print(f"Experiment: {config['training']['experiment_name']}")

    with mlflow.start_run() as run:
        print(f"Run ID: {run.info.run_id}")

        # Log parameters
        mlflow.log_params(config["model"]["params"])
        mlflow.log_param("test_size", config["data"]["test_size"])
        mlflow.log_param("random_state", config["data"]["random_state"])

        # Train model
        model, feature_engineer, metrics = train_model(config)

        # Log metrics
        mlflow.log_metrics(metrics)
        print(f"Metrics: {metrics}")

        # Save artifacts locally
        save_artifacts(model, feature_engineer)

        # Log artifacts to MLflow
        mlflow.log_artifacts("models")

        # Log model to MLflow registry
        mlflow.sklearn.log_model(
            model,
            artifact_path="model",
            registered_model_name="fraud-detection-model",
        )

        # Log feature engineer
        mlflow.log_artifact("models/feature_engineer.pkl")

        print("Model logged to MLflow registry")
        print(
            f"Run URL: {tracking_uri}/#/experiments/{run.info.experiment_id}/runs/{run.info.run_id}"
        )


def train_local(config_path: str = "configs/model_config.yaml") -> None:
    """Train model locally without MLflow (fallback)."""
    config = load_config(config_path)

    print("Training locally (MLflow disabled)")

    model, feature_engineer, metrics = train_model(config)
    save_artifacts(model, feature_engineer)

    print(f"Metrics: {metrics}")
    print("Model saved to models/")


if __name__ == "__main__":
    # Check if MLflow is available
    use_mlflow = os.getenv("MLFLOW_ENABLED", "true").lower() == "true"

    if use_mlflow:
        try:
            train_with_mlflow()
        except Exception as e:
            print(f"MLflow training failed: {e}")
            print("Falling back to local training...")
            train_local()
    else:
        train_local()
