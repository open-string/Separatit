# Provision the signed vendor driver on a disposable Actions VM for the live routing smoke test.
param([Parameter(Mandatory)][string]$Archive)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {
    throw 'This fixture runs only on a GitHub-hosted Windows test machine.'
}
$manifest = Get-Content "$PSScriptRoot/../Separatit/Assets/VBCable.json" -Raw | ConvertFrom-Json
if ((Get-FileHash $Archive).Hash -ne $manifest.sha256) { throw 'Unexpected driver archive.' }
$target = Join-Path $env:RUNNER_TEMP 'separatit-cable-fixture'
Expand-Archive $Archive $target -Force
$catalog = Get-AuthenticodeSignature (Join-Path $target 'vbaudio_cable64_win10.cat')
if ($catalog.Status -ne 'Valid') { throw "Driver catalog: $($catalog.Status)" }
$inf = Join-Path $target 'vbMmeCable64_win10.inf'
pnputil.exe /add-driver $inf
if ($LASTEXITCODE -ne 0) { throw "Could not stage the signed driver ($LASTEXITCODE)." }

# Register the root-enumerated device as in Microsoft's DevCon install sample.
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
public static class TestAudioDevice {
    [StructLayout(LayoutKind.Sequential)] struct DeviceInfo {
        public uint Size; public Guid Class; public uint Node; public UIntPtr Reserved;
    }
    [DllImport("setupapi.dll", SetLastError=true)] static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid type, IntPtr hwnd);
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool SetupDiCreateDeviceInfoW(IntPtr set, string name, ref Guid type, string description, IntPtr hwnd, uint flags, ref DeviceInfo info);
    [DllImport("setupapi.dll", SetLastError=true)] static extern bool SetupDiSetDeviceRegistryPropertyW(IntPtr set, ref DeviceInfo info, uint key, byte[] data, uint size);
    [DllImport("setupapi.dll", SetLastError=true)] static extern bool SetupDiCallClassInstaller(uint action, IntPtr set, ref DeviceInfo info);
    [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
    public static void Register() {
        var media = new Guid("4d36e96c-e325-11ce-bfc1-08002be10318");
        var set = SetupDiCreateDeviceInfoList(ref media, IntPtr.Zero);
        if (set == new IntPtr(-1)) throw new Win32Exception();
        try {
            var device = new DeviceInfo { Size = (uint)Marshal.SizeOf(typeof(DeviceInfo)) };
            var hardware = Encoding.Unicode.GetBytes("VBAudioVACWDM\0\0");
            if (!SetupDiCreateDeviceInfoW(set, "MEDIA", ref media, null, IntPtr.Zero, 1, ref device) ||
                !SetupDiSetDeviceRegistryPropertyW(set, ref device, 1, hardware, (uint)hardware.Length) ||
                !SetupDiCallClassInstaller(0x19, set, ref device)) throw new Win32Exception();
        } finally { SetupDiDestroyDeviceInfoList(set); }
    }
}
'@
[TestAudioDevice]::Register()
pnputil.exe /add-driver $inf /install
if ($LASTEXITCODE -notin @(0, 3010)) { throw "Could not install the test audio device ($LASTEXITCODE)." }
$deadline = (Get-Date).AddSeconds(22)
do {
    $render = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' -and $_.Status -eq 'OK' })
    if ($render.Count -ge 2) { break }
    Start-Sleep -Milliseconds 500
} while ((Get-Date) -lt $deadline)
Get-PnpDevice -Class Media,AudioEndpoint -PresentOnly | Format-Table Status,Class,FriendlyName,InstanceId
if ($render.Count -lt 2) { throw 'The live test needs two active render endpoints.' }
'SEPARATIT_REQUIRE_ROUTE_TEST=1' >> $env:GITHUB_ENV
