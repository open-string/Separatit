param(
    [Parameter(Mandatory)][string]$Stage,
    [string]$Compiler = $env:INNO_SETUP_COMPILER,
    [hashtable]$CodeSigning
)

$ErrorActionPreference = 'Stop'
$stagePath = (Get-Item -LiteralPath $Stage).FullName
if (!(Test-Path -LiteralPath (Join-Path $stagePath 'Separatit.exe') -PathType Leaf)) {
    throw 'The published Separatit.exe is missing from the staging directory.'
}
$output = Split-Path $stagePath -Parent
$project = [xml](Get-Content (Join-Path $PSScriptRoot 'Separatit/Separatit.csproj') -Raw)
$version = [string]$project.Project.PropertyGroup.Version
$fileVersion = [string]$project.Project.PropertyGroup.FileVersion
if (!$Compiler) {
    $Compiler = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
    if (!$Compiler) { $Compiler = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" }
}
if (!(Test-Path -LiteralPath $Compiler -PathType Leaf)) {
    throw 'Install Inno Setup 6 or set INNO_SETUP_COMPILER to the path to ISCC.exe.'
}
if ($CodeSigning) {
    & (Join-Path $PSScriptRoot 'Sign-Package.ps1') -Package $stagePath @CodeSigning
}
& $Compiler "/DAppVersion=$version" "/DAppFileVersion=$fileVersion" "/DStageDir=$stagePath" "/DOutputDir=$output" (Join-Path $PSScriptRoot 'Separatit.iss')
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed ($LASTEXITCODE)." }
$setup = Join-Path $output 'Separatit-Windows-x64-Setup.exe'
if ($CodeSigning) {
    & (Join-Path $PSScriptRoot 'Sign-Package.ps1') -Package $setup @CodeSigning
}
Write-Host "Built $((Get-Item -LiteralPath $setup).FullName)"
