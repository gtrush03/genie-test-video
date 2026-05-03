#!/bin/bash
set -e

KEY="$GENIE_SERVICE_GEMINI_API_KEY"
if [ -z "$KEY" ]; then
  echo "ERROR: GENIE_SERVICE_GEMINI_API_KEY not set"
  exit 1
fi

PROMPT="A stark broadcast test card: white text 'GENIE TEST 001' centered on a pure dark background, thin orange border frame, minimalist sans-serif, static shot, industrial clean aesthetic, 4 seconds, verification-grade."
DURATION=4
ASPECT="16:9"
MODEL="veo-3.0-fast-generate-001"

echo "[1/4] Submitting Veo job..."
JOB=$(curl -sS -X POST "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:predictLongRunning?key=${KEY}" \
  -H "Content-Type: application/json" \
  -d "$(jq -nc --arg p "$PROMPT" --arg a "$ASPECT" --argjson d "$DURATION" \
    '{instances:[{prompt:$p}],parameters:{aspectRatio:$a,durationSeconds:$d,sampleCount:1}}')" \
  | jq -r '.name')

echo "Job: $JOB"

if [ -z "$JOB" ] || [ "$JOB" == "null" ]; then
  echo "ERROR: Failed to submit job"
  exit 1
fi

echo ""
echo "[2/4] Polling for completion (typically 30-90 seconds)..."
ATTEMPT=0
MAX_ATTEMPTS=20
while [ $ATTEMPT -lt $MAX_ATTEMPTS ]; do
  ATTEMPT=$((ATTEMPT + 1))
  STATUS=$(curl -sS "https://generativelanguage.googleapis.com/v1beta/${JOB}?key=${KEY}")
  
  if echo "$STATUS" | jq -e '.done == true' > /dev/null 2>&1; then
    echo "✓ Done at attempt $ATTEMPT"
    echo "$STATUS" > /tmp/veo-test/op.json
    break
  fi
  
  echo "  ⏳ Attempt $ATTEMPT/$MAX_ATTEMPTS still running..."
  sleep 8
done

if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
  echo "ERROR: Job did not complete within time limit"
  exit 1
fi

echo ""
echo "[3/4] Extracting video URI..."
VIDEO_URI=$(jq -r '.response.generateVideoResponse.generatedSamples[0].video.uri // .response.predictions[0].videoUri // empty' /tmp/veo-test/op.json)

if [ -z "$VIDEO_URI" ]; then
  echo "ERROR: Could not extract video URI. Response:"
  jq '.' /tmp/veo-test/op.json
  exit 1
fi

echo "URI: $VIDEO_URI"

echo ""
echo "[4/4] Downloading video..."
cd /tmp/veo-test
if curl -sSL "${VIDEO_URI}&key=${KEY}" -o video.mp4 2>/dev/null; then
  :
elif curl -sSL "${VIDEO_URI}?key=${KEY}" -o video.mp4 2>/dev/null; then
  :
else
  echo "ERROR: Failed to download video"
  exit 1
fi

ls -lh /tmp/veo-test/video.mp4
echo "✓ Video ready"
