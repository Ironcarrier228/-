$ErrorActionPreference = "Stop"

if (-not (Get-Command rojo -ErrorAction SilentlyContinue)) {
    Write-Error "Rojo CLI is not installed or is not on PATH. Install it first: https://rojo.space/docs/v7/getting-started/installation/"
    exit 1
}

rojo plugin install
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
