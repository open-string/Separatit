param(
    [ValidateSet("x64")][string]$Architecture = "x64",
    [string]$Configuration = "Release",
    [switch]$TestNative,
    [switch]$IncludeTestKit,
    [hashtable]$CodeSigning
)

$ErrorActionPreference = "Stop"
if ($IncludeTestKit) { $TestNative = [switch]::Present }
$root = Split-Path $PSScriptRoot -Parent
$native = Join-Path $root "build/windows-$Architecture"
$stageName = "Separatit-Windows-$Architecture"
if ($IncludeTestKit) { $stageName += "-SCNet-test" }
$stage = Join-Path $root "dist/$stageName"
$platform = "x64"
$models = @("models/sprime_v2_f16.gguf", "models/scnet_plain_t80_f32.gguf")
$driver = Get-Content (Join-Path $PSScriptRoot 'Separatit/Assets/VBCable.json') -Raw | ConvertFrom-Json
$cableArchive = Join-Path $root 'build/VB-CABLE.zip'

function Invoke-Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) { throw "$program failed with exit code $LASTEXITCODE." }
}

if (!$env:VULKAN_SDK -or !(Test-Path (Join-Path $env:VULKAN_SDK "Bin/glslc.exe"))) {
    throw "Install the Vulkan SDK (https://vulkan.lunarg.com/sdk/home) and open a new terminal so VULKAN_SDK is set."
}

foreach ($relative in $models) {
    $model = Join-Path $root $relative
    if (!(Test-Path $model) -or (Get-Item $model).Length -lt 1048576) {
        Invoke-Checked "git" @("-C", $root, "lfs", "pull", "--include=$relative", "--exclude=")
    }
    if (!(Test-Path $model) -or (Get-Item $model).Length -lt 1048576) { throw "A separation model is missing: $model" }
}

Invoke-Checked "cmake" @("-S", (Join-Path $PSScriptRoot "native"), "-B", $native,
    "-A", $platform, "-DGGML_NATIVE=OFF", "-DSRF_USE_METAL=OFF", "-DSRF_BUILD_TOOLS=$([int]$TestNative.IsPresent)")
Invoke-Checked "cmake" @("--build", $native, "--config", $Configuration, "--target", "separatit_native", "--parallel")
if ($TestNative) {
    Invoke-Checked "cmake" @("--build", $native, "--config", $Configuration, "--target", "scnet_abi_check", "--parallel")
}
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
Copy-Item -LiteralPath (Join-Path $native 'SCNet-Eigen-LICENSE.txt') -Destination (Join-Path $stage 'licenses')
if ($IncludeTestKit) {
    $qa = Join-Path $stage 'scnet-test'
    Invoke-Checked "python" @((Join-Path $root 'engine/tools/check_scnet.py'), '--prepare-test-kit', $qa)
    Copy-Item -LiteralPath (Join-Path $native "engine/$Configuration/scnet_abi_check.exe") -Destination $qa
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'tests/Test-SCNet.ps1') -Destination $qa
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'tests/Test-SCNet.cmd') -Destination $stage
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'tests/Test-GPU.cmd') -Destination $stage
    (git -C $root rev-parse HEAD).Trim() | Set-Content (Join-Path $qa 'commit.txt') -Encoding ascii
}
if ($IncludeTestKit) {
    $package = "$stage.zip"
    Compress-Archive -Path "$stage/*" -DestinationPath $package -Force
    Write-Host "Built $package"
    if ($null -ne $CodeSigning) {
        & (Join-Path $PSScriptRoot 'Sign-Package.ps1') -Package $package @CodeSigning
    }
} else {
    & (Join-Path $PSScriptRoot 'Build-Installer.ps1') -Stage $stage -CodeSigning $CodeSigning
}
