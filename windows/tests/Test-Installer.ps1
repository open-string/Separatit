param(
    [Parameter(Mandatory)][string]$InstallDir,
    [string]$Installer,
    [string]$Stage,
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Separatit.lnk'
$registryKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Openstring.Separatit_is1'

function Run-Setup([string]$Executable, [string[]]$Arguments) {
    $process = Start-Process -FilePath $Executable -ArgumentList $Arguments -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "$Executable exited with code $($process.ExitCode)." }
}

if ($Uninstall) {
    $uninstaller = Join-Path $InstallDir 'unins000.exe'
    if (!(Test-Path -LiteralPath $uninstaller)) { return }
    Run-Setup $uninstaller @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART')
    if ((Test-Path -LiteralPath (Join-Path $InstallDir 'Separatit.exe')) -or
        (Test-Path -LiteralPath $shortcut) -or (Test-Path -LiteralPath $registryKey)) {
        throw 'Uninstall left the mixer, Start menu shortcut, or Apps entry behind.'
    }
    Write-Host 'Uninstall verified.'
    return
}

Run-Setup (Resolve-Path -LiteralPath $Installer).Path @('/VERYSILENT', '/SUPPRESSMSGBOXES',
    '/NORESTART', '/SP-', '/LANG=english', "/DIR=`"$InstallDir`"")
if ((Get-ItemProperty -LiteralPath $registryKey).DisplayName -ne 'Separatit') {
    throw 'Missing Separatit in Installed apps.'
}
$link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
if ($link.TargetPath -ne (Join-Path $InstallDir 'Separatit.exe')) { throw 'The Start menu shortcut has the wrong target.' }
$source = (Resolve-Path -LiteralPath $Stage).Path
foreach ($file in Get-ChildItem -LiteralPath $source -File -Recurse) {
    $relative = $file.FullName.Substring($source.Length + 1)
    $installed = Join-Path $InstallDir $relative
    if ((Get-FileHash -LiteralPath $installed).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
        throw "Installed file differs from the published payload: $relative"
    }
}
Get-FileHash -LiteralPath $Installer
Write-Host 'Installer, payload, Installed apps entry, and Start menu shortcut verified.'
