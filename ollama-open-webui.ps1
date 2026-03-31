# ============================================
# CONFIG
# ============================================
$networkName = "ollama-net"
$ollamaContainer = "ollama"
$webuiContainer = "open-webui"
$model = "codellama"

# ============================================
# STEP 1 - Create Docker Network (if not exists)
# ============================================
Write-Host "Creating Docker network..."
docker network inspect $networkName *> $null 2>&1
if ($LASTEXITCODE -ne 0) {
    docker network create $networkName | Out-Null
    Write-Host "Network created."
} else {
    Write-Host "Network already exists."
}

# ============================================
# STEP 2 - Remove existing containers (cleanup)
# ============================================
Write-Host "Removing existing containers (if any)..."
docker rm -f $ollamaContainer *> $null 2>&1
docker rm -f $webuiContainer *> $null 2>&1

# ============================================
# STEP 3 - Run Ollama Container (GPU enabled)
# ============================================
Write-Host "Starting Ollama container with GPU support..."
docker run -d `
  --name $ollamaContainer `
  --network $networkName `
  -p 11434:11434 `
  --gpus all `
  -v ollama:/root/.ollama `
  --restart unless-stopped `
  ollama/ollama | Out-Null

# Wait for Ollama API to be ready
Write-Host "Waiting for Ollama API to become available..."
$maxAttempts = 30
$attempt = 0
$ready = $false

while (-not $ready -and $attempt -lt $maxAttempts) {
    try {
        $response = Invoke-WebRequest -Uri "http://localhost:11434" -UseBasicParsing -TimeoutSec 2
        if ($response.StatusCode -eq 200) {
            $ready = $true
        }
    } catch {
        Start-Sleep -Seconds 2
        $attempt++
    }
}

if (-not $ready) {
    Write-Host "⚠️ Ollama did not respond in time, continuing anyway..."
} else {
    Write-Host "Ollama is ready."
}

# ============================================
# STEP 4 - Pull Model
# ============================================
Write-Host "Pulling model: $model"
docker exec $ollamaContainer ollama pull $model

# ============================================
# STEP 5 - Run Open WebUI
# ============================================
Write-Host "Starting Open WebUI..."
docker run -d `
  --name $webuiContainer `
  --network $networkName `
  -p 3000:8080 `
  -e OLLAMA_BASE_URL=http://ollama:11434 `
  -v open-webui:/app/backend/data `
  --restart unless-stopped `
  ghcr.io/open-webui/open-webui:main | Out-Null

# ============================================
# STEP 6 - Verify GPU (optional check)
# ============================================
Write-Host ""
Write-Host "Checking GPU availability inside container..."
docker exec $ollamaContainer nvidia-smi 2>$null

# ============================================
# DONE
# ============================================
Write-Host ""
Write-Host "============================================"
Write-Host "✅ Setup Complete!"
Write-Host "Open WebUI: http://localhost:3000"
Write-Host "Ollama API: http://localhost:11434"
Write-Host "Model: $model"
Write-Host "============================================"
Write-Host ""
Write-Host "👉 To verify GPU usage, run: nvidia-smi"
Write-Host "   Then send a prompt in the UI and watch for GPU activity."
