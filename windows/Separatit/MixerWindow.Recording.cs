using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Automation;
using Microsoft.Win32;

namespace Separatit;

public partial class MixerWindow
{
    private OutputRecording? recording;
    private RecordingTake? pendingRecording;
    private string? recordingNotice;
    private bool recordingBusy, confirmingRecordingQuit;
    private long recordingStarted, displayedRecordingSeconds = -1;

    private string RecordingAction => Text(recording is not null ? "stopRecording" :
        pendingRecording is not null ? "saveRecording" : "recordOutput");

    private async void ToggleRecording(object? sender, RoutedEventArgs? args)
    {
        if (recordingBusy || quitting) return;
        if (recording is { } active)
            await FinishRecording(active, interrupted: false, save: true);
        else if (pendingRecording is not null)
            await SaveRecording();
        else if (!changing && jam && audio.CanRecord)
        {
            try
            {
                recording = audio.StartRecording();
                recordingStarted = Environment.TickCount64;
                displayedRecordingSeconds = -1;
                recordingNotice = null;
            }
            catch (Exception error)
            {
                Debug.WriteLine(error);
                recordingNotice = "recordFailed";
            }
            RefreshControls();
        }
    }

    private async Task FinishRecording(OutputRecording active, bool interrupted, bool save)
    {
        if (recording != active) return;
        recording = null;
        recordingBusy = true;
        RefreshControls();
        try
        {
            pendingRecording = await audio.FinishRecording(active);
            recordingNotice = pendingRecording is null ? "recordFailed" : interrupted ? "recordingInterrupted" : null;
        }
        catch (Exception error)
        {
            Debug.WriteLine(error);
            recordingNotice = "recordFailed";
        }
        finally { RecordingOperationFinished(); }
        if (save && !quitting && pendingRecording is not null) await SaveRecording();
    }

    private async Task<bool> SaveRecording()
    {
        if (pendingRecording is not { } take) return true;
        if (!IsVisible) RestoreWindow();
        recordingBusy = true;
        RefreshControls();
        try
        {
            var dialog = new SaveFileDialog
            {
                Title = Text("saveRecording"),
                InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyMusic),
                FileName = string.Empty,
                DefaultExt = ".wav",
                Filter = "WAV (*.wav)|*.wav",
                AddExtension = true
            };
            dialog.FileOk += (_, args) =>
            {
                if (!string.IsNullOrWhiteSpace(Path.GetFileNameWithoutExtension(dialog.FileName)) &&
                    Path.GetExtension(dialog.FileName).Equals(".wav", StringComparison.OrdinalIgnoreCase)) return;
                args.Cancel = true;
                MessageBox.Show(this, Text("recordingFileType"), "Separatit", MessageBoxButton.OK, MessageBoxImage.Information);
            };
            if (dialog.ShowDialog(this) != true) return false;
            await Task.Run(() => take.Save(dialog.FileName));
            ClearRecording();
            return true;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Debug.WriteLine(error);
            recordingNotice = "saveFailed";
            return false;
        }
        finally { RecordingOperationFinished(); }
    }

    private void DiscardRecording(object? sender, RoutedEventArgs args)
    {
        if (recordingBusy || pendingRecording is null) return;
        if (MessageBox.Show(this, Text("discardRecordingQuestion"), "Separatit", MessageBoxButton.YesNo,
                MessageBoxImage.Warning, MessageBoxResult.No) == MessageBoxResult.Yes)
            DeleteRecording();
        RefreshControls();
    }

    private bool DeleteRecording()
    {
        try
        {
            pendingRecording?.Discard();
            ClearRecording();
            return true;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Debug.WriteLine(error);
            recordingNotice = "discardFailed";
            return false;
        }
    }

    private void ClearRecording()
    {
        pendingRecording = null;
        recordingNotice = null;
    }

    private void RecordingOperationFinished()
    {
        recordingBusy = false;
        RefreshControls();
        if (quitting && !confirmingRecordingQuit) _ = Dispatcher.InvokeAsync(Close);
    }

    private void RefreshRecordingControls()
    {
        bool capturing = recording is not null;
        bool unsaved = pendingRecording is not null;
        RecordingControls.Visibility = jam || capturing || unsaved || recordingBusy || recordingNotice is not null
            ? Visibility.Visible : Visibility.Collapsed;
        RecordButton.Content = RecordingAction;
        RecordButton.IsEnabled = !recordingBusy && (capturing || unsaved || (!changing && jam && audio.CanRecord));
        RecordButton.ToolTip = capturing || unsaved || RecordButton.IsEnabled
            ? RecordingAction + " (Ctrl+Shift+R)" : Text("recordingUnavailable");
        DiscardButton.Content = Text("discardRecording");
        DiscardButton.Visibility = unsaved ? Visibility.Visible : Visibility.Collapsed;
        DiscardButton.IsEnabled = !recordingBusy;
        RecordingTime.Visibility = capturing ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(RecordingTime, Text("recordingStatus"));
        RecordingNotice.Text = recordingNotice is not null ? Text(recordingNotice) : unsaved ? Text("unsavedRecording") : "";
        RecordingNotice.Visibility = RecordingNotice.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
        UpdateRecordingTime();
    }

    private void UpdateRecordingTime()
    {
        if (recording is null) return;
        long seconds = (Environment.TickCount64 - recordingStarted) / 1000;
        if (seconds == displayedRecordingSeconds) return;
        displayedRecordingSeconds = seconds;
        RecordingElapsed.Text = $"{seconds / 60:00}:{seconds % 60:00}";
    }

    private async void BeforeClose(object? sender, CancelEventArgs args)
    {
        if (showInTray && !quitting)
        {
            args.Cancel = true;
            HideMixer();
            return;
        }
        if (changing || recordingBusy || confirmingRecordingQuit)
        {
            args.Cancel = true;
            quitting = true;
            return;
        }
        if (recording is null && pendingRecording is null) return;

        args.Cancel = true;
        quitting = confirmingRecordingQuit = true;
        bool close = false;
        try
        {
            if (recording is { } active) await FinishRecording(active, interrupted: false, save: false);
            if (pendingRecording is null) { close = true; return; }
            RestoreWindow();
            var response = MessageBox.Show(this, Text("quitUnsavedQuestion") + "\n\n" + Text("quitUnsavedNote"),
                "Separatit", MessageBoxButton.YesNoCancel, MessageBoxImage.Warning);
            if (response == MessageBoxResult.Yes) close = await SaveRecording();
            else if (response == MessageBoxResult.No) close = DeleteRecording();
        }
        finally
        {
            confirmingRecordingQuit = false;
            quitting = close;
            RefreshControls();
            if (close) _ = Dispatcher.InvokeAsync(Close);
        }
    }
}
