# Separatit for Windows runs the separator on a discrete GPU through Vulkan, so the package is x64 only
# (Windows on Arm PCs have integrated GPUs). Building needs the Vulkan SDK.
param(
    [ValidateSet("x64")][string]$Architecture = "x64",
    [string]$Configuration = "Release"
)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$native = Join-Path $root "build/windows-$Architecture"
$stage = Join-Path $root "dist/Separatit-Windows-$Architecture"
$package = "$stage.zip"
$platform = "x64"
$models = @("models/sprime_k13000ema_f16.gguf", "models/band_soup_v4_f32.gguf") | ForEach-Object { Join-Path $root $_ }
$driver = Get-Content (Join-Path $PSScriptRoot 'Separatit/Assets/VBCable.json') -Raw | ConvertFrom-Json
$cableArchive = Join-Path $root 'build/VB-CABLE.zip'

function Invoke-Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) { throw "$program failed with exit code $LASTEXITCODE." }
}

if (!$env:VULKAN_SDK -or !(Test-Path (Join-Path $env:VULKAN_SDK "Bin/glslc.exe"))) {
    throw "Install the Vulkan SDK (https://vulkan.lunarg.com/sdk/home) and open a new terminal so VULKAN_SDK is set."
}

foreach ($model in $models) {
    if (!(Test-Path $model) -or (Get-Item $model).Length -lt 1048576) {
        Invoke-Checked "git" @("-C", $root, "lfs", "pull", "--include=models/sprime_k13000ema_f16.gguf,models/band_soup_v4_f32.gguf", "--exclude=")
    }
    if (!(Test-Path $model) -or (Get-Item $model).Length -lt 1048576) { throw "A separation model is missing: $model" }
}

Invoke-Checked "cmake" @("-S", (Join-Path $PSScriptRoot "native"), "-B", $native,
    "-A", $platform, "-DGGML_NATIVE=OFF", "-DSRF_USE_METAL=OFF")
Invoke-Checked "cmake" @("--build", $native, "--config", $Configuration, "--target", "separatit_native", "--parallel")
$dll = Join-Path $native "$Configuration/separatit_native.dll"
Invoke-Checked "dotnet" @("publish", (Join-Path $PSScriptRoot "Separatit/Separatit.csproj"), "-c", $Configuration,
    "-r", "win-$Architecture", "--self-contained", "true", "-o", $stage, "-p:SeparatitNativeDll=$dll")
if (!(Test-Path $cableArchive) -or (Get-FileHash $cableArchive).Hash -ne $driver.sha256) {
    Invoke-WebRequest -Uri $driver.url -OutFile $cableArchive
}
if ((Get-FileHash $cableArchive).Hash -ne $driver.sha256) { throw 'The official VB-CABLE archive failed SHA-256 verification.' }
$drivers = Join-Path $stage 'drivers'
New-Item -ItemType Directory -Path $drivers -Force | Out-Null
Copy-Item -LiteralPath $cableArchive -Destination $drivers
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'VBCable-NOTICE.txt') -Destination $drivers
Compress-Archive -Path "$stage/*" -DestinationPath $package -Force
Write-Host "Built $package"
