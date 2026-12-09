using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Media;
using Microsoft.Win32;

namespace Separatit;

public partial class MixerWindow
{
    private OutputRecording? recording;
    private RecordingTake? pendingRecording;
    private string? recordingNotice;
    private bool recordingBusy, confirmingRecordingQuit;
    private static readonly Geometry RecordingDot = new EllipseGeometry(new Point(7, 7), 6, 6);
    private static readonly Geometry RecordingStop = new RectangleGeometry(new Rect(1, 1, 12, 12));
    private static readonly Geometry RecordingSave = Geometry.Parse("M 7,0 L 7,9 M 3,6 L 7,10 11,6 M 1,9 L 1,13 13,13 13,9");

    private string RecordingAction => Text(recording is not null ? "stopRecording" :
        pendingRecording is not null ? "saveRecording" : "recordOutput");

    private async void ToggleRecording(object? sender, RoutedEventArgs? args)
    {
        if (recordingBusy || quitting) return;
        if (recording is { } active)
            await FinishRecording(active, interrupted: false, save: true);
        else if (pendingRecording is not null)
            await SaveRecording();
        else if (!changing)
        {
            recordingBusy = true;
            RefreshControls();
            try
            {
                recording = await audio.StartRecording(CurrentRoute());
                recordingNotice = null;
            }
            catch (Exception error)
            {
                Debug.WriteLine(error);
                recordingNotice = "recordFailed";
            }
            finally { RecordingOperationFinished(); }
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
        RecordMark.Data = capturing ? RecordingStop : unsaved ? RecordingSave : RecordingDot;
        RecordMark.Fill = unsaved ? Brushes.Transparent : BrushFor("Record");
        RecordMark.Stroke = unsaved ? BrushFor("Ink") : null;
        RecordButton.Background = BrushFor(capturing ? "RecordFill" : "Circle");
        AutomationProperties.SetName(RecordButton, RecordingAction);
        RecordButton.IsEnabled = !recordingBusy && (capturing || unsaved || !changing);
        RecordButton.ToolTip = RecordingAction + " (Ctrl+Shift+R)";
        DiscardButton.Content = Text("discardRecording");
        DiscardButton.Visibility = unsaved ? Visibility.Visible : Visibility.Collapsed;
        DiscardButton.IsEnabled = !recordingBusy;
        RecordingNotice.Text = recordingNotice is not null ? Text(recordingNotice) : unsaved ? Text("unsavedRecording") : "";
        RecordingFeedback.Visibility = RecordingNotice.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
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
