# Sign or verify a Separatit staging directory, installer, or legacy test ZIP.
[CmdletBinding(DefaultParameterSetName='Verify')]
param(
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory, ParameterSetName='Verify')][switch]$VerifyOnly,
    [Parameter(Mandatory, ParameterSetName='Store')][ValidatePattern('^[a-fA-F0-9]{40}$')][string]$CertificateThumbprint,
    [Parameter(Mandatory, ParameterSetName='Cloud')][string]$Dlib,
    [Parameter(Mandatory, ParameterSetName='Cloud')][string]$Metadata,
    [Parameter(Mandatory, ParameterSetName='Cloud')]
    [Parameter(ParameterSetName='Verify')][string]$ExpectedPublisher,
    [string]$TimestampUrl,
    [string]$SignTool
)
$ErrorActionPreference = 'Stop'
$item = Get-Item -LiteralPath $Package
$stageOnly = $item.PSIsContainer
$installerOnly = !$stageOnly -and $item.Extension -eq '.exe'
if (!$stageOnly -and !$installerOnly -and $item.Extension -ne '.zip') { throw 'Expected a directory, an installer EXE, or a test ZIP.' }
$work = Join-Path ([IO.Path]::GetTempPath()) ("separatit-sign-" + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $work 'package'
$pending = $null
$own = @('Separatit.exe', 'Separatit.dll', 'separatit_native.dll', 'scnet-test/scnet_abi_check.exe', 'scnet-test/Test-SCNet.ps1')
# Review new unsigned dependencies before signing them under the publisher's identity.
$dependencies = @('libopenblas.dll', 'NAudio.dll', 'NAudio.Asio.dll', 'NAudio.Core.dll', 'NAudio.Midi.dll',
    'NAudio.Wasapi.dll', 'NAudio.WinForms.dll', 'NAudio.WinMM.dll')

function Assert-Publisher($signature, [string]$name) {
    if ($signature.Status -ne 'Valid' -or $signature.SignatureType -ne 'Authenticode') {
        throw "$name has no valid embedded Authenticode signature ($($signature.Status))."
    }
    $cert = $signature.SignerCertificate
    if ($cert.Subject -eq $cert.Issuer -or !$signature.TimeStamperCertificate) {
        throw "$name requires a trusted code-signing certificate and a timestamp."
    }
    if ($CertificateThumbprint -and $cert.Thumbprint -ne $CertificateThumbprint) {
        throw "$name was signed with an unexpected certificate."
    }
    if ($ExpectedPublisher -and $cert.GetNameInfo('SimpleName', $false) -ne $ExpectedPublisher) {
        throw "$name was signed by an unexpected publisher: $($cert.Subject)"
    }
}

function Sign-Files([string[]]$paths) {
    if (!$paths.Count) { return }
    if (!$SignTool) {
        $tool = Get-Command signtool.exe -ErrorAction SilentlyContinue
        if ($tool) { $SignTool = $tool.Source }
        else {
            $sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10/bin'
            $SignTool = Get-ChildItem "$sdk/*/x64/signtool.exe" |
                Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1 -ExpandProperty FullName
        }
    }
    if (!$SignTool) { throw 'Install SignTool from the Windows SDK.' }
    if ($CertificateThumbprint) {
        $identity = @('/s','My','/sha1',$CertificateThumbprint)
        if (!$TimestampUrl) { $TimestampUrl = 'http://timestamp.digicert.com' }
    } else {
        $identity = @('/dlib',(Get-Item -LiteralPath $Dlib).FullName,'/dmdf',(Get-Item -LiteralPath $Metadata).FullName)
        if (!$TimestampUrl) { $TimestampUrl = 'http://timestamp.acs.microsoft.com' }
    }
    & $SignTool sign /v /fd SHA256 /tr $TimestampUrl /td SHA256 @identity @paths
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed ($LASTEXITCODE)." }
}

if ($installerOnly) {
    if (!$VerifyOnly) { Sign-Files @($item.FullName) }
    Assert-Publisher (Get-AuthenticodeSignature -LiteralPath $item.FullName) $item.Name
    return
}

try {
    if ($stageOnly) { $stage = $item.FullName }
    else { Expand-Archive -LiteralPath $item.FullName -DestinationPath $stage }
    $stage = (Get-Item -LiteralPath $stage).FullName
    foreach ($name in $own[0..2]) {
        if (!(Test-Path -LiteralPath (Join-Path $stage $name) -PathType Leaf)) { throw "Missing $name." }
    }
    $driver = Get-Content (Join-Path $PSScriptRoot 'Separatit/Assets/VBCable.json') -Raw | ConvertFrom-Json
    if ((Get-FileHash -LiteralPath (Join-Path $stage 'drivers/VB-CABLE.zip')).Hash -ne $driver.sha256) {
        throw 'The bundled VB-CABLE archive does not match the original.'
    }

    if ($VerifyOnly) {
        Assert-Publisher (Get-AuthenticodeSignature -LiteralPath (Join-Path $stage 'Separatit.exe')) 'Separatit.exe'
    } else {
        # Command files do not support Authenticode. The signed app provides --test-gpu directly.
        foreach ($shortcut in 'Test-GPU.cmd', 'Test-SCNet.cmd') {
            $copy = Join-Path $stage $shortcut
            if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy }
        }
    }

    $toSign = @()
    $firstParty = @()
    foreach ($file in Get-ChildItem -LiteralPath $stage -Recurse -File) {
        $relative = $file.FullName.Substring($stage.Length + 1).Replace('\', '/')
        if ($file.Extension -in '.cmd', '.bat') { throw "Unsigned command launcher: $relative" }
        if ($file.Extension -notin '.exe', '.dll', '.ps1') { continue }
        $sig = Get-AuthenticodeSignature -LiteralPath $file.FullName
        if ($relative -in $own) { $firstParty += $file }
        if ($sig.Status -eq 'Valid' -and $sig.SignatureType -eq 'Authenticode') { continue }
        if ($VerifyOnly -or $sig.Status -ne 'NotSigned' -or ($relative -notin $own -and $relative -notin $dependencies)) {
            throw "Cannot verify $relative ($($sig.Status))."
        }
        $toSign += $file
    }

    Sign-Files @($toSign.FullName)
    $app = Get-AuthenticodeSignature -LiteralPath (Join-Path $stage 'Separatit.exe')
    Assert-Publisher $app 'Separatit.exe'
    if (!$ExpectedPublisher) { $ExpectedPublisher = $app.SignerCertificate.GetNameInfo('SimpleName', $false) }
    foreach ($file in @($firstParty + $toSign | Sort-Object FullName -Unique)) {
        Assert-Publisher (Get-AuthenticodeSignature -LiteralPath $file.FullName) $file.Name
    }
    Write-Host "Verified publisher: $ExpectedPublisher"
    if (!$VerifyOnly -and !$stageOnly) {
        $destination = Join-Path $item.DirectoryName ($item.BaseName + '-signed.zip')
        $pending = Join-Path $item.DirectoryName ([guid]::NewGuid().ToString('N') + '.zip')
        Compress-Archive -Path "$stage/*" -DestinationPath $pending
        if ([IO.File]::Exists($destination)) { [IO.File]::Replace($pending, $destination, $null) }
        else { [IO.File]::Move($pending, $destination) }
        Write-Host "Signed package: $destination"
    }
} finally {
    if ($pending -and (Test-Path -LiteralPath $pending)) { Remove-Item -LiteralPath $pending }
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
