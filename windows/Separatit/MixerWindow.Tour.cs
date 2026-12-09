using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;

namespace Separatit;

public partial class MixerWindow
{
    private static readonly string[] TourSteps = ["source", "separate", "vocals", "drums", "jam"];
    private int tourStep;
    private Button? tourNext, tourSkip, tourRouting;

    private FrameworkElement TourTarget => tourStep switch
    {
        0 => SourceTitle, 1 => SeparateButton, 2 => tracks[0].MuteButton,
        3 => tracks[2].MuteButton, _ => JamButton
    };

    internal void ShowTour()
    {
        if (!IsVisible) RestoreWindow();
        tourStep = 0;
        TourLayer.Visibility = Visibility.Visible;
        TourLayer.SizeChanged -= TourResized;
        TourLayer.SizeChanged += TourResized;
        TourLayer.UpdateLayout();
        RenderTour();
        tourNext?.Focus();
    }

    private void TourResized(object sender, SizeChangedEventArgs args) => RenderTour();

    private void TourAction(ButtonBase control)
    {
        if (TourLayer.Visibility == Visibility.Visible && control == TourTarget) AdvanceTour();
    }

    private void AdvanceTour()
    {
        if (tourStep == TourSteps.Length - 1) { FinishTour(); return; }
        tourStep++;
        RenderTour();
        tourNext?.Focus();
    }

    private void FinishTour()
    {
        TourLayer.SizeChanged -= TourResized;
        TourLayer.Visibility = Visibility.Collapsed;
        TourLayer.Children.Clear();
        tourSkip = tourNext = tourRouting = null;
        finishedTour = true;
        SaveSettings();
        SeparateButton.Focus();
    }

    private bool HandleTourKey(KeyEventArgs e)
    {
        if (TourLayer.Visibility != Visibility.Visible || Keyboard.Modifiers.HasFlag(ModifierKeys.Control)) return false;
        if (e.Key == Key.Escape) FinishTour();
        else if (e.Key == Key.Enter && !e.IsRepeat)
        {
            if (Keyboard.FocusedElement == tourSkip) FinishTour();
            else if (Keyboard.FocusedElement == TourTarget || Keyboard.FocusedElement == tourRouting) return false;
            else AdvanceTour();
        }
        else if (e.Key == Key.Tab)
        {
            FrameworkElement?[] stops = [TourTarget, tourRouting, tourSkip, tourNext];
            var order = stops.OfType<FrameworkElement>().Where(control => control.Focusable).ToArray();
            int index = Array.IndexOf(order, Keyboard.FocusedElement as FrameworkElement);
            int dir = Keyboard.Modifiers.HasFlag(ModifierKeys.Shift) ? -1 : 1;
            order[(index + dir + order.Length) % order.Length].Focus();
        }
        else return false;
        e.Handled = true;
        return true;
    }

    private void RenderTour()
    {
        double width = TourLayer.ActualWidth, height = TourLayer.ActualHeight;
        if (width < 80 || height < 80 || TourLayer.Visibility != Visibility.Visible) return;
        var target = TourTarget;
        var top = target.TranslatePoint(new Point(), TourLayer);
        var hole = new Rect(top, target.RenderSize);
        hole.Inflate(5, 4);
        var ring = new RectangleGeometry(hole, hole.Height / 2, hole.Height / 2);
        var outside = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(new Rect(0, 0, width, height)), ring);
        TourLayer.Children.Clear();
        TourLayer.Children.Add(new Path { Data = outside, Fill = new SolidColorBrush(Color.FromArgb(114, 0, 0, 0)) });
        TourLayer.Children.Add(new Path { Data = ring, Stroke = BrushFor("Accent"), StrokeThickness = 2, IsHitTestVisible = false });
        // The Mac's guide card: rounded, lifted by a shadow rather than outlined.
        var card = new Grid { Width = Math.Min(282, width - 20) };
        card.Children.Add(new Border
        {
            Background = BrushFor("Card"), CornerRadius = new CornerRadius(12),
            Effect = new DropShadowEffect { Color = Colors.Black, Direction = 270, ShadowDepth = 4, BlurRadius = 24, Opacity = .3 }
        });
        var body = new StackPanel();
        card.Children.Add(new Border { Background = BrushFor("Card"), CornerRadius = new CornerRadius(12), Padding = new Thickness(16, 14, 16, 14), Child = body });
        string key = "tour." + TourSteps[tourStep];
        string title = Text(key + ".title"), instruction = Text(key + ".body");
        body.Children.Add(new TextBlock { Text = title, TextWrapping = TextWrapping.Wrap, FontSize = 15, FontWeight = FontWeights.SemiBold });
        body.Children.Add(new TextBlock { Text = instruction, TextWrapping = TextWrapping.Wrap, Foreground = BrushFor("Secondary"),
            FontSize = 12, Margin = new Thickness(0, 6, 0, 14) });
        tourRouting = null;
        if (tourStep == 0)
        {
            tourRouting = new Button { Content = Text("audioRouting"), Style = (Style)FindResource("TextButton"),
                MinHeight = 24, FontSize = 12, Margin = new Thickness(0, 0, 0, 8), HorizontalAlignment = HorizontalAlignment.Left };
            AutomationProperties.SetAutomationId(tourRouting, "tour.audioRouting");
            tourRouting.Click += async (_, _) => await PickIsolation();
            body.Children.Add(tourRouting);
        }
        var actions = new DockPanel();
        var buttons = new StackPanel { Orientation = Orientation.Horizontal };
        DockPanel.SetDock(buttons, Dock.Right);
        actions.Children.Add(buttons);
        tourSkip = null;
        if (tourStep < TourSteps.Length - 1)
        {
            tourSkip = TourButton("tour.skip", FinishTour);
            buttons.Children.Add(tourSkip);
        }
        tourNext = TourButton(tourStep < TourSteps.Length - 1 ? "tour.next" : "tour.done", AdvanceTour);
        tourNext.Style = (Style)FindResource("AccentButton");
        tourNext.Padding = new Thickness(14, 0, 14, 0);
        tourNext.Margin = new Thickness(14, 0, 0, 0);
        AutomationProperties.SetHelpText(tourNext, title + " " + instruction);
        buttons.Children.Add(tourNext);
        var dots = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        for (int i = 0; i < TourSteps.Length; i++)
            dots.Children.Add(new Ellipse { Width = 5, Height = 5, Margin = new Thickness(0, 0, 5, 0), Fill = BrushFor(i <= tourStep ? "Ink" : "Rail") });
        actions.Children.Add(dots);
        body.Children.Add(actions);
        TourLayer.Children.Add(card);
        card.Measure(new Size(card.Width, double.PositiveInfinity));
        double y = hole.Bottom + 10;
        if (y + card.DesiredSize.Height > height - 8) y = hole.Top - card.DesiredSize.Height - 10;
        Canvas.SetLeft(card, Math.Clamp(hole.Left + hole.Width / 2 - card.Width / 2, 8, width - card.Width - 8));
        Canvas.SetTop(card, Math.Clamp(y, 5, Math.Max(5, height - card.DesiredSize.Height - 5)));
    }

    private Button TourButton(string key, Action action)
    {
        var button = new Button { Content = Text(key), Style = (Style)FindResource("TextButton"),
            Height = 24, FontSize = 12, FontWeight = FontWeights.Medium };
        AutomationProperties.SetAutomationId(button, key);
        button.Click += (_, _) => action();
        return button;
    }
}
