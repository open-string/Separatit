param(
    [ValidateSet("x64", "arm64")][string]$Architecture = "x64",
    [string]$Configuration = "Release"
)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$native = Join-Path $root "build/windows-$Architecture"
$stage = Join-Path $root "dist/Seperatit-Windows-$Architecture"
$package = "$stage.zip"
$platform = if ($Architecture -eq "arm64") { "ARM64" } else { "x64" }
$model = Join-Path $root "models/sprime_k13000ema_f16.gguf"

function Invoke-Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) { throw "$program failed with exit code $LASTEXITCODE." }
}

if (!(Test-Path $model) -or (Get-Item $model).Length -lt 1048576) {
    Invoke-Checked "git" @("-C", $root, "lfs", "pull", "--include=models/sprime_k13000ema_f16.gguf", "--exclude=")
}
if (!(Test-Path $model) -or (Get-Item $model).Length -lt 1048576) { throw "The Balanced model is missing." }

Invoke-Checked "cmake" @("-S", (Join-Path $PSScriptRoot "native"), "-B", $native,
    "-A", $platform, "-DGGML_NATIVE=OFF", "-DSRF_USE_METAL=OFF")
Invoke-Checked "cmake" @("--build", $native, "--config", $Configuration, "--target", "seperatit_native", "--parallel")
$dll = Join-Path $native "$Configuration/seperatit_native.dll"
Invoke-Checked "dotnet" @("publish", (Join-Path $PSScriptRoot "Seperatit/Seperatit.csproj"), "-c", $Configuration,
    "-r", "win-$Architecture", "--self-contained", "true", "-o", $stage, "-p:SeperatitNativeDll=$dll")
Compress-Archive -Path "$stage/*" -DestinationPath $package -Force
Write-Host "Built $package"
