# Runs on stock Windows PowerShell. All test audio is synthetic.
param([switch]$AllowSlowRunner)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$exe = Join-Path $PSScriptRoot 'scnet_abi_check.exe'
$model = Join-Path $root 'models/scnet_plain_t80_f32.gguf'
$env:PATH = "$root;$env:PATH"
$report = Join-Path $root 'SCNet-report.txt'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("Separatit-SCNet-" + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
$offsets = Get-Content (Join-Path $PSScriptRoot 'offsets.json') -Raw | ConvertFrom-Json

function Log([string]$line) {
    Write-Host $line
    Add-Content -LiteralPath $report -Value $line -Encoding UTF8
}
function Write-Input([int]$rate, [int]$seconds) {
    $seed = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot "input-$rate.f32"))
    $half = [int]($seed.Length / 2)
    $file = [IO.File]::Create((Join-Path $temp 'input.f32'))
    try {
        foreach ($channel in 0,1) {
            for ($i = 0; $i -lt $seconds; $i += 2) { $file.Write($seed, $channel * $half, $half) }
        }
    } finally { $file.Dispose() }
}
function Run-Trial([string[]]$Options) {
    $oldPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'  # The native tool reports its timing on stderr.
    # The process inherits a Unicode working directory. Use ASCII relative
    # filenames at the native CLI boundary, including on legacy code pages.
    Push-Location -LiteralPath $temp
    try {
        $lines = @(& $exe 'model.gguf' 'input.f32' 'out.f32' @Options 2>&1)
        $code = $LASTEXITCODE
    } finally { Pop-Location; $ErrorActionPreference = $oldPreference }
    $message = ($lines | ForEach-Object { "$_" }) -join [Environment]::NewLine
    Log $message
    return @{ Code = $code; Message = $message }
}
function Check-Stems([int]$rate, [int]$seconds) {
    $actual = [IO.BinaryReader]::new([IO.File]::OpenRead((Join-Path $temp 'out.f32')))
    $gold = [IO.BinaryReader]::new([IO.File]::OpenRead((Join-Path $PSScriptRoot "scnet-$rate.f32")))
    try {
        $frames = [long]($actual.BaseStream.Length / 32)
        $tail = if ($rate -eq 44100) { 32767 } else { 0 }
        if ($actual.BaseStream.Length % 32 -or $frames -lt $rate*$seconds -or $frames -gt $rate*$seconds+$tail) {
            throw "Incomplete $rate Hz output ($frames frames)"
        }
        $errors = foreach ($ch in 0..7) {
            [double]$err = 0
            [double]$energy = 0
            foreach ($pos in $offsets.([string]$rate)) {
                $actual.BaseStream.Position = 4L * ($ch * $frames + $pos)
                foreach ($j in 0..3) {
                    [double]$expected = $gold.ReadSingle()
                    $delta = $actual.ReadSingle() - $expected
                    $err += $delta * $delta
                    $energy += $expected * $expected
                }
            }
            $rms = [Math]::Sqrt($err / $energy)
            if (!($rms -lt 0.002)) { throw "Stem mismatch at $rate Hz, plane $ch (relative RMS $rms)" }
            $rms.ToString('G4', [Globalization.CultureInfo]::InvariantCulture)
        }
        Log "$rate Hz eight-channel relative RMS error: $($errors -join ', ')"
    } finally { $actual.Dispose(); $gold.Dispose() }
}

$exitCode = 1
try {
    'Separatit SCNet CPU test' | Set-Content -LiteralPath $report -Encoding UTF8
    Log "Build: $(Get-Content (Join-Path $PSScriptRoot 'commit.txt') -Raw)"
    $cpu = Get-CimInstance Win32_Processor
    Log "CPU: $($cpu.Name -join ', ') / $([Environment]::ProcessorCount) logical processors"
    Log "OS: $([Environment]::OSVersion.VersionString)"
    Copy-Item -LiteralPath $model -Destination (Join-Path $temp 'model.gguf')
    Log 'Measuring 60 seconds of stereo audio...'
    Write-Input 44100 60
    $offline = Run-Trial -Options @('--model')
    if ($offline.Code -ne 0 -or $offline.Message -notmatch 'RTF ([0-9.]+)') { throw 'CPU model benchmark failed' }
    $rtf = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture)
    Check-Stems 44100 60

    Log 'Checking 12 seconds at the real 48 kHz playback clock...'
    Write-Input 48000 12
    $live = Run-Trial -Options @()
    $liveOk = $live.Code -eq 0 -and $live.Message -match 'starved 0\s'
    if ($liveOk) {
        Check-Stems 48000 12
    } else {
        if ($live.Message -notmatch 'starved [1-9][0-9]*\s') { throw 'The 48 kHz host test failed' }
        Log 'Real-time playback missed its deadline. Checking numerical output separately at a slower clock.'
        $scale = [Math]::Max(2.0, 1.8 * $rtf + 0.5).ToString('F3', [Globalization.CultureInfo]::InvariantCulture)
        $slow = Run-Trial -Options @("--pace=$scale")
        if ($slow.Code -ne 0) { throw 'The relaxed-clock host test failed' }
        Check-Stems 48000 12
    }
    Log 'Model and 48 kHz stem comparison: PASS'
    if ($liveOk -and $rtf -lt 1) {
        Log 'Real-time CPU separation: PASS'
        $exitCode = 0
    } else {
        Log 'Real-time CPU separation: BELOW REAL TIME on this computer'
        $exitCode = if ($AllowSlowRunner) { 0 } else { 2 }
    }
} catch { Log "FAILED: $_" }
finally {
    if (Test-Path $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
    Write-Host "Report: $report"
}
exit $exitCode
