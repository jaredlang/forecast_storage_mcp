# GCS Picture Upload Implementation - MCP Server

## Completed Changes

All changes to support forecast picture uploads to Google Cloud Storage have been successfully implemented in the forecast_storage_mcp repository.

### 1. GCS Operations Module (✅ Complete)
**File**: [tools/gcs_operations.py](tools/gcs_operations.py) (NEW)

Implements two core functions:
- `upload_picture_to_gcs()` - Upload base64-encoded pictures to GCS bucket
- `download_picture_from_gcs()` - Download pictures from GCS as base64 (optional, for future use)


**Features**:
- Parses forecast timestamps for safe filename generation
- Sets proper content-types based on file extension
- Generates GCS URLs in `gs://bucket/city/timestamp.ext` format
- Comprehensive error handling and logging

### 2. Database Schema Updates (✅ Complete)
**File**: [schema.sql](schema.sql) (MODIFIED)

Added columns:
- `picture_url TEXT` - Stores GCS URL for forecast pictures

Added index:
```sql
CREATE INDEX IF NOT EXISTS idx_picture_url ON forecasts(picture_url)
WHERE picture_url IS NOT NULL;
```

**Backward Compatibility**: Columns are nullable, existing forecasts remain valid.

### 3. Upload Forecast Tool Updates (✅ Complete)
**File**: [tools/forecast_operations.py](tools/forecast_operations.py) (MODIFIED)

**upload_forecast() changes**:
- Added `picture_data` parameter (base64 string, optional)
- Added `picture_format` parameter (default: "png")
- Uploads picture to GCS before database insert
- Stores GCS URL in `picture_url` column
- Graceful degradation if GCS upload fails (forecast succeeds without picture)
- Returns picture_url in response

**New imports**:
```python
import logging
from .gcs_operations import upload_picture_to_gcs, delete_picture_from_gcs
```

### 4. Get Cached Forecast Tool Updates (✅ Complete)
**File**: [tools/forecast_operations.py](tools/forecast_operations.py) (MODIFIED)

**get_cached_forecast() changes**:
- Added `picture_url` to SELECT query
- Returns `picture_url` in response dictionary
- Weather agent will download from GCS using this URL

### 5. Database Cleanup Operations (✅ Complete)
**File**: [tools/cleanup_operations.py](tools/cleanup_operations.py) (NEW)

**cleanup_old_forecasts() function**:
- Deletes forecast records older than `max_age_days` (default: 7)
- Retrieves picture URLs before deletion
- Explicitly deletes associated GCS pictures
- Returns statistics (forecasts_deleted, pictures_deleted)
- Comprehensive error handling

**SQL Implementation**:
```sql
DELETE FROM forecasts
WHERE created_at < NOW() - INTERVAL '%s days'
RETURNING picture_url
```

### 6. MCP Server Updates (✅ Complete)
**File**: [server.py](server.py) (MODIFIED)

**upload_forecast tool**:
- Added `picture_data` and `picture_format` to input schema
- Updated description to mention picture support
- Passes picture parameters to forecast_operations.upload_forecast()

**New cleanup_old_forecasts tool**:
- Registered as MCP tool
- Input: `max_age_days` (default: 7)
- Returns cleanup statistics
- Can be called via MCP or HTTP endpoint

**Updated imports**:
```python
from tools.cleanup_operations import cleanup_old_forecasts
```

### 7. Dependencies (✅ Complete)
**File**: [requirements.txt](requirements.txt) (MODIFIED)

Added:
```
google-cloud-storage>=2.10.0
```

## Configuration Required

### Environment Variables

Add to `.env` or Cloud Run environment:
```bash
# Required for GCS operations
GCS_BUCKET_NAME=your-project-weather-forecast-pictures
```

### GCS Bucket Setup

1. **Create bucket**:
```bash
gsutil mb -p $GOOGLE_CLOUD_PROJECT \
  -c STANDARD \
  -l us-central1 \
  gs://weather-forecast-pictures
```

2. **Set lifecycle policy** (7-day retention):
```json
{
  "lifecycle": {
    "rule": [{
      "action": {"type": "Delete"},
      "condition": {"age": 7}
    }]
  }
}
```

Save as `gcs-lifecycle.json` and apply:
```bash
gsutil lifecycle set gcs-lifecycle.json gs://weather-forecast-pictures
```

3. **Set IAM permissions**:
```bash
# MCP server service account (read/write/delete)
gcloud projects add-iam-policy-binding $GOOGLE_CLOUD_PROJECT \
  --member=serviceAccount:mcp-server@${GOOGLE_CLOUD_PROJECT}.iam.gserviceaccount.com \
  --role=roles/storage.objectAdmin
```

### Database Migration

Run on Cloud SQL instance:
```sql
-- Add picture columns
ALTER TABLE forecasts
ADD COLUMN picture_url TEXT DEFAULT NULL;

-- Add index
CREATE INDEX IF NOT EXISTS idx_picture_url ON forecasts(picture_url)
WHERE picture_url IS NOT NULL;

-- Add comment
COMMENT ON COLUMN forecasts.picture_url IS
'GCS URL for forecast picture (gs://bucket/city/timestamp.png)';
```

## Deployment

### Install Dependencies
```bash
pip install -r requirements.txt
```

### Deploy to Cloud Run
```bash
# Build and deploy
gcloud run deploy forecast-storage-mcp \
  --source . \
  --region us-central1 \
  --set-env-vars GCS_BUCKET_NAME=${GOOGLE_CLOUD_PROJECT}-weather-forecast-pictures
```

### Test Locally
```bash
# Set environment variables
export GCS_BUCKET_NAME=your-project-weather-forecast-pictures

# Run in stdio mode
python server.py

# Or run in HTTP mode
export MCP_TRANSPORT=http
export PORT=8080
python server.py
```

## API Examples

### Upload Forecast with Picture
```python
await _call_mcp_tool_remote("upload_forecast", {
    "city": "chicago",
    "forecast_text": "Sunny and warm today...",
    "audio_data": "base64_audio_data_here",
    "picture_data": "base64_picture_data_here",  # NEW
    "picture_format": "png",                      # NEW
    "forecast_at": "2026-01-09T12:00:00Z",
    "ttl_minutes": 30,
    "language": "en",
    "locale": "en-US"
})
```

**Response**:
```json
{
  "status": "success",
  "forecast_id": "uuid-here",
  "picture_url": "gs://bucket/chicago/2026-01-09_120000.png",
  "sizes": {
    "text": 1234,
    "audio": 567890,
    "total": 569124
  }
}
```

### Get Cached Forecast with Picture
```python
result = await _call_mcp_tool_remote("get_cached_forecast", {
    "city": "chicago"
})
```

**Response**:
```json
{
  "cached": true,
  "forecast_text": "Sunny and warm...",
  "audio_data": "base64_audio_data",
  "picture_url": "gs://bucket/chicago/2026-01-09_120000.png",
  "age_seconds": 300,
  "forecast_at": "2026-01-09T12:00:00Z",
  "expires_at": "2026-01-09T12:30:00Z"
}
```

### Cleanup Old Forecasts
```python
result = await _call_mcp_tool_remote("cleanup_old_forecasts", {
    "max_age_days": 7
})
```

**Response**:
```json
{
  "status": "success",
  "forecasts_deleted": 15,
  "pictures_deleted": 12,
  "max_age_days": 7
}
```

## File Structure

```
forecast_storage_mcp/
├── server.py                          # MCP server (MODIFIED)
├── schema.sql                         # Database schema (MODIFIED)
├── requirements.txt                   # Dependencies (MODIFIED)
├── tools/
│   ├── forecast_operations.py         # Upload/get forecast (MODIFIED)
│   ├── gcs_operations.py              # GCS operations (NEW)
│   ├── cleanup_operations.py          # Database cleanup (NEW)
│   ├── connection.py                  # Database connection
│   └── encoding.py                    # Text encoding
└── tests/
    └── (test files)
```

## Testing Checklist

- [ ] Upload forecast with picture - verify GCS upload
- [ ] Upload forecast without picture - verify graceful handling
- [ ] Get cached forecast with picture - verify picture_url returned
- [ ] Get cached forecast without picture - verify null handling
- [ ] Cleanup old forecasts - verify database and GCS deletion
- [ ] GCS upload failure - verify forecast succeeds without picture
- [ ] Database schema migration applied successfully
- [ ] Environment variables configured correctly
- [ ] IAM permissions set correctly

## Architecture Flow

```
┌─────────────────────────────────────────────────────────┐
│ Picture Upload Flow                                     │
├─────────────────────────────────────────────────────────┤
│ 1. Weather Agent: Read local picture → Base64 encode   │
│ 2. MCP Client: Send via upload_forecast tool           │
│ 3. MCP Server: Decode base64 → Upload to GCS           │
│ 4. GCS: Store in bucket/city/timestamp.ext             │
│ 5. MCP Server: Store GCS URL in Cloud SQL              │
│ 6. MCP Server: Return upload status + GCS URL          │
└─────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────┐
│ Picture Retrieval Flow                                  │
├─────────────────────────────────────────────────────────┤
│ 1. Weather Agent: Request cached forecast              │
│ 2. MCP Server: Query Cloud SQL → Return picture_url    │
│ 3. Weather Agent: Download from GCS using URL          │
│ 4. Weather Agent: Write to local output/ directory     │
│ 5. Weather Agent: Store path in FORECAST_PICTURE state │
└─────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────┐
│ Cleanup Flow (7-day retention)                         │
├─────────────────────────────────────────────────────────┤
│ 1. Trigger: Manual/scheduled cleanup_old_forecasts     │
│ 2. MCP Server: Delete records older than 7 days        │
│ 3. MCP Server: Retrieve picture URLs before deletion   │
│ 4. MCP Server: Delete pictures from GCS                │
│ 5. GCS Lifecycle: Auto-delete pictures after 7 days    │
└─────────────────────────────────────────────────────────┘
```

## Error Handling

All picture operations are **non-fatal**:
- If GCS upload fails → Store picture_url = NULL, forecast succeeds
- If GCS download fails → Agent handles gracefully, returns text + audio only
- If picture missing in cache → Agent receives picture_url = NULL
- If cleanup fails → Logged but doesn't block future operations

## Related Documentation

- [Weather Agent Implementation](../weather-lab/IMPLEMENTATION_SUMMARY.md)
- [Detailed Implementation Plan](../weather-lab/.claude/plans/cached-stargazing-ocean.md)
