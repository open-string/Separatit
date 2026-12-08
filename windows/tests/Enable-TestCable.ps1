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
    public static void Register(string hardwareId) {
        var media = new Guid("4d36e96c-e325-11ce-bfc1-08002be10318");
        var set = SetupDiCreateDeviceInfoList(ref media, IntPtr.Zero);
        if (set == new IntPtr(-1)) throw new Win32Exception();
        try {
            var device = new DeviceInfo { Size = (uint)Marshal.SizeOf(typeof(DeviceInfo)) };
            var hardware = Encoding.Unicode.GetBytes(hardwareId + "\0\0");
            if (!SetupDiCreateDeviceInfoW(set, "MEDIA", ref media, null, IntPtr.Zero, 1, ref device) ||
                !SetupDiSetDeviceRegistryPropertyW(set, ref device, 1, hardware, (uint)hardware.Length) ||
                !SetupDiCallClassInstaller(0x19, set, ref device)) throw new Win32Exception();
        } finally { SetupDiDestroyDeviceInfoList(set); }
    }
}
[ComImport, Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IFixturePolicy {
    void GetMixFormat(); void GetDeviceFormat(); void ResetDeviceFormat(); void SetDeviceFormat();
    void GetProcessingPeriod(); void SetProcessingPeriod(); void GetShareMode(); void SetShareMode();
    void GetPropertyValue(); void SetPropertyValue();
    [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string endpoint, int role);
}
[ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] public class FixturePolicy {}
public static class FixtureOutput {
    public static void Select(string id) {
        var policy = (IFixturePolicy)new FixturePolicy();
        try { for (int role=0; role<3; role++) Marshal.ThrowExceptionForHR(policy.SetDefaultEndpoint(id, role)); }
        finally { Marshal.ReleaseComObject(policy); }
    }
}
'@
[TestAudioDevice]::Register('VBAudioVACWDM')
pnputil.exe /add-driver $inf /install
if ($LASTEXITCODE -notin @(0, 3010)) { throw "Could not install the test audio device ($LASTEXITCODE)." }
# A second independent adapter stands in for the user's speakers. The two inputs
# of the basic VB-CABLE driver share a bus and cannot model a separate monitor.
$monitorZip = Join-Path $env:RUNNER_TEMP 'vac471-fixture.zip'
Invoke-WebRequest 'https://software.muzychenko.net/trials/vac471.zip' -OutFile $monitorZip
if ((Get-FileHash $monitorZip).Hash -ne '380338e5cf4e9186c7e5fc44db1509761369e61eafbb650b139a58f7c3ecf2a6') { throw 'Unexpected monitor fixture archive.' }
$monitorFolder = Join-Path $env:RUNNER_TEMP 'separatit-monitor-fixture'
Expand-Archive $monitorZip $monitorFolder -Force
if ((Get-AuthenticodeSignature (Join-Path $monitorFolder 'vrtaucbl.cat')).Status -ne 'Valid') { throw 'Unsigned fixture driver catalog.' }
$monitorInf = Join-Path $monitorFolder 'vrtaucbl.inf'
pnputil.exe /add-driver $monitorInf
if ($LASTEXITCODE -ne 0) { throw 'Could not stage the test monitor.' }
[TestAudioDevice]::Register('VirtualAudioCable_83ed7f0e')
pnputil.exe /add-driver $monitorInf /install
if ($LASTEXITCODE -notin @(0, 3010)) { throw 'Could not install the test monitor.' }
$deadline = (Get-Date).AddSeconds(25)
do {
    $render = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' -and $_.Status -eq 'OK' })
    $speaker = $render | Where-Object { $_.FriendlyName -match '\(Virtual Audio Cable\)$' } | Select-Object -First 1
    if ($speaker -and $render.Count -ge 3) { break }
    Start-Sleep -Milliseconds 500
} while ((Get-Date) -lt $deadline)
Get-PnpDevice -Class Media,AudioEndpoint -PresentOnly | Format-Table Status,Class,FriendlyName,InstanceId
if (!$speaker -or $render.Count -lt 3) { throw 'The live test needs two independent audio adapters.' }
[FixtureOutput]::Select($speaker.InstanceId.Substring('SWD\MMDEVAPI\'.Length))
Write-Host "Fixture monitor: $($speaker.FriendlyName)"
'SEPARATIT_REQUIRE_ROUTE_TEST=1' >> $env:GITHUB_ENV
