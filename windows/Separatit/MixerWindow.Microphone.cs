using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Threading;
using NAudio.CoreAudioApi;
using NAudio.CoreAudioApi.Interfaces;

namespace Separatit;

public partial class MixerWindow
{
    // An automatic headphone route lasts only while the physical mic is selected.
    // The output the user chose stays in preferences.
    private string? headphoneOutput, headphoneName, lastHeadphones;
    private MMDeviceEnumerator? watchedDevices;
    private DeviceNotifications? deviceNotifications;
    private DispatcherTimer? deviceDebounce;

    internal bool ConfirmHeadphones()
    {
        if (!IsVisible) RestoreWindow();
        var dialog = new Window
        {
            Owner = this, Title = Text("practice"), Width = 310, SizeToContent = SizeToContent.Height,
            ResizeMode = ResizeMode.NoResize, WindowStartupLocation = WindowStartupLocation.CenterOwner, ShowInTaskbar = false
        };
        dialog.Resources.MergedDictionaries.Add(Resources);
        dialog.SetResourceReference(BackgroundProperty, "Surface");
        dialog.SetResourceReference(ForegroundProperty, "Ink");
        var body = new StackPanel { Margin = new Thickness(22) };
        body.Children.Add(new TextBlock { Text = Text("useHeadphones"), FontSize = 16, TextWrapping = TextWrapping.Wrap,
            FontWeight = FontWeights.SemiBold, TextAlignment = TextAlignment.Center });
        var ok = new Button { Content = Text("headphonesConnected"), IsDefault = true, MinHeight = 32,
            Style = (Style)FindResource("QuietButton"), Margin = new Thickness(0, 16, 0, 0),
            Padding = new Thickness(12, 4, 12, 4), HorizontalAlignment = HorizontalAlignment.Center };
        ok.SetResourceReference(BackgroundProperty, "Active");
        ok.Foreground = System.Windows.Media.Brushes.Black;
        ok.Click += (_, _) => dialog.DialogResult = true;
        body.Children.Add(ok);
        dialog.Content = body;
        dialog.PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) dialog.DialogResult = false; };
        dialog.ContentRendered += (_, _) => ok.Focus();
        return dialog.ShowDialog() == true;
    }

    private void UpdateOutputTitle()
    {
        string name = headphoneOutput is not null ? headphoneName! : outputTitle ?? Text("defaultOutput");
        OutputButton.Content = name + "  ˅";
        OutputButton.ToolTip = name;
        AutomationProperties.SetHelpText(OutputButton, name);
    }

    private void ClearHeadphones()
    {
        lastHeadphones = headphoneOutput = headphoneName = null;
        UpdateOutputTitle();
    }

    private static bool IsHeadphoneDevice(MMDevice device)
    {
        var properties = device.Properties;
        var form = PropertyKeys.PKEY_AudioEndpoint_FormFactor;
        // Windows EndpointFormFactor.Headphones and Headset (mmdeviceapi.h).
        return properties.Contains(form) && Convert.ToInt32(properties[form].Value) is 3 or 5;
    }

    private Endpoint? FindHeadphones()
    {
        if (sendToCable) return null;
        try
        {
            var headphones = Endpoints(DataFlow.Render).Where(e => e.Headphones && !e.IsCable && e.Id != isolation).ToArray();
            if (headphones.Length == 0) return null;
            using var devices = new MMDeviceEnumerator();
            string? preferred = null;
            if (devices.HasDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia))
            {
                using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
                preferred = endpoint.ID;
            }
            return headphones.FirstOrDefault(e => e.Id == preferred)
                ?? headphones.FirstOrDefault(e => e.Id == lastHeadphones) ?? headphones[0];
        }
        catch (COMException) { return null; }
    }

    private void SelectHeadphones()
    {
        var detected = FindHeadphones();
        lastHeadphones = headphoneOutput = detected?.Id;
        headphoneName = detected?.Name;
        UpdateOutputTitle();
    }

    private void WatchAudioDevices()
    {
        deviceDebounce = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(250) };
        deviceDebounce.Tick += async (_, _) =>
        {
            deviceDebounce.Stop();
            if (!jam || input is null || sendToCable || quitting) return;
            if (changing) { deviceDebounce.Start(); return; }
            var detected = FindHeadphones();
            if (lastHeadphones == detected?.Id) return;
            if (headphoneOutput is not null && detected is null)
            {
                // A disconnected headset must not send a live mic to loudspeakers.
                await SetInput(null, 0, -1, Text("chooseInput"));
                ShowNotice(Text("useHeadphones"));
                return;
            }
            await EditRoute(() =>
            {
                lastHeadphones = headphoneOutput = detected?.Id;
                headphoneName = detected?.Name;
                UpdateOutputTitle();
            });
        };
        try
        {
            watchedDevices = new MMDeviceEnumerator();
            deviceNotifications = new DeviceNotifications(() => Dispatcher.BeginInvoke(() =>
            {
                if (quitting || !jam || input is null) return;
                deviceDebounce.Stop(); deviceDebounce.Start();
            }));
            watchedDevices.RegisterEndpointNotificationCallback(deviceNotifications);
        }
        catch (COMException) { watchedDevices?.Dispose(); watchedDevices = null; deviceNotifications = null; }
    }

    private void StopWatchingDevices()
    {
        deviceDebounce?.Stop();
        if (deviceNotifications is not null)
        {
            try { watchedDevices?.UnregisterEndpointNotificationCallback(deviceNotifications); }
            catch (COMException) { }
        }
        watchedDevices?.Dispose();
        watchedDevices = null;
    }

    private sealed class DeviceNotifications(Action changed) : IMMNotificationClient
    {
        public void OnDeviceStateChanged(string id, DeviceState state) => changed();
        public void OnDeviceAdded(string id) => changed();
        public void OnDeviceRemoved(string id) => changed();
        public void OnDefaultDeviceChanged(DataFlow flow, Role role, string id)
        {
            if (flow == DataFlow.Render && role == Role.Multimedia) changed();
        }
        public void OnPropertyValueChanged(string id, PropertyKey key)
        {
            if (key.Equals(PropertyKeys.PKEY_AudioEndpoint_FormFactor)) changed();
        }
    }
}
