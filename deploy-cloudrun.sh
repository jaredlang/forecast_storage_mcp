#!/bin/bash

# Exit on error
set -e

# Configuration variables
PROJECT_ID=$(gcloud config get-value project)
REGION="${GCP_REGION:-us-central1}"
SERVICE_NAME="${SERVICE_NAME:-forecast-storage-mcp}"
TAG="${TAG:-latest}"

PORT="${PORT:-8080}"
MEMORY="${MEMORY:-512Mi}"
CPU="${CPU:-1}"
MAX_INSTANCES="${MAX_INSTANCES:-10}"
MIN_INSTANCES="${MIN_INSTANCES:-0}"
TIMEOUT="${TIMEOUT:-300}"

CLOUD_SQL_INSTANCE="weather-forecasts"
CLOUD_SQL_PASSWORD_SECRET="forecast_db_password:latest"
GCS_BUCKET_NAME="${GCS_BUCKET_NAME:-weather-forecast-pictures}"
FORECAST_TTL_MINUTES="${FORECAST_TTL_MINUTES:-120}"

# Construct full image path
IMAGE_PATH="gcr.io/${PROJECT_ID}/${SERVICE_NAME}:${TAG}"

echo "================================================"
echo "Deploying to Cloud Run"
echo "================================================"
echo "Project ID: ${PROJECT_ID}"
echo "Region: ${REGION}"
echo "Service Name: ${SERVICE_NAME}"
echo "Image: ${IMAGE_PATH}"
echo "Port: ${PORT}"
echo "Memory: ${MEMORY}"
echo "CPU: ${CPU}"
echo "Max Instances: ${MAX_INSTANCES}"
echo "Min Instances: ${MIN_INSTANCES}"
echo "Timeout: ${TIMEOUT}s"
echo "================================================"

# Deploy to Cloud Run
gcloud run deploy "${SERVICE_NAME}" \
    --image="${IMAGE_PATH}" \
    --platform=managed \
    --project="${PROJECT_ID}" \
    --region="${REGION}" \
    --port="${PORT}" \
    --memory="${MEMORY}" \
    --cpu="${CPU}" \
    --max-instances="${MAX_INSTANCES}" \
    --min-instances="${MIN_INSTANCES}" \
    --timeout="${TIMEOUT}" \
    --allow-unauthenticated \
    --set-env-vars "GCP_PROJECT_ID=${PROJECT_ID}" \
    --set-env-vars "CLOUD_SQL_REGION=${REGION}" \
    --set-env-vars "CLOUD_SQL_INSTANCE=${CLOUD_SQL_INSTANCE}" \
    --set-env-vars "CLOUD_SQL_DB=weather" \
    --set-env-vars "CLOUD_SQL_USER=postgres" \
    --set-env-vars "GCS_BUCKET_NAME=${GCS_BUCKET_NAME}" \
    --set-env-vars "FORECAST_TTL_MINUTES=${FORECAST_TTL_MINUTES}" \
    --set-secrets "CLOUD_SQL_PASSWORD=${CLOUD_SQL_PASSWORD_SECRET}" \
    --add-cloudsql-instances "${PROJECT_ID}:${REGION}:${CLOUD_SQL_INSTANCE}" \
    --set-env-vars "MCP_TRANSPORT=http"

echo "================================================"
echo "Deployment completed successfully!"
echo "================================================"

# Get the service URL
echo "Service URL:"
gcloud run services describe $SERVICE_NAME \
    --region $REGION \
    --format 'value(status.url)'

echo "================================================"
