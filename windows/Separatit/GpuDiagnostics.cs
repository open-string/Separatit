using System.Diagnostics;
using System.IO;
using System.Text.Json;

namespace Separatit;

internal static class GpuDiagnostics
{
    // Uses the mixer's actual model, native queues and device selection. No audio endpoints needed.
    internal static int Run(string reportPath)
    {
        const int rate = AudioMixer.Rate, block = 480, seconds = 20;
        var result = new Dictionary<string, object> {
            ["requested"] = "GPU (Vulkan)", ["modelFile"] = NativeAudio.BalancedModel, ["sampleRate"] = rate
        };
        IntPtr stream = IntPtr.Zero;
        GpuTuning? tuning = null;
        int exitCode = 1;
        try
        {
            var clock = Stopwatch.StartNew();
            stream = NativeAudio.OpenSelectedSeparator(EngineMode.Gpu, out tuning, exhaustive: true);
            result["device"] = NativeAudio.DeviceLabel(stream);
            if (NativeAudio.VulkanInfo(stream) is { } info) result["vulkanCapabilities"] = info;
            result["prepareMs"] = clock.ElapsedMilliseconds;
            var left = new float[block];
            var right = new float[block];
            var output = new float[block * 8];
            var energy = new double[4];
            clock.Restart();
            for (int frame = 0; frame < rate * seconds; frame += block)
            {
                for (int i = 0; i < block; i++)
                {
                    double t = (frame + i) / (double)rate;
                    double beat = .22 * Math.Exp(-12 * (t % .5)) * Math.Sin(2 * Math.PI * 62 * t);
                    left[i] = (float)(beat + .14 * Math.Sin(2 * Math.PI * 330 * t));
                    right[i] = (float)(beat + .12 * Math.Sin(2 * Math.PI * 277 * t));
                }
                if (NativeAudio.sep_split_process(stream, left, right, block, output) < 0)
                    throw new IOException(NativeAudio.StreamError(stream));
                for (int i = 0; i < output.Length; i++) energy[i / (2 * block)] += output[i] * (double)output[i];
                var remaining = TimeSpan.FromSeconds((frame + block) / (double)rate) - clock.Elapsed;
                if (remaining > TimeSpan.Zero) Thread.Sleep(remaining);
            }
            var steps = NativeAudio.sep_split_steps(stream);
            var budget = NativeAudio.sep_split_step_audio_ms(stream);
            var starved = NativeAudio.sep_split_starved(stream);
            bool producedAudio = energy.All(e => double.IsFinite(e) && e > 0);
            result["modelPeakMiB"] = Math.Round(NativeAudio.sep_split_peak_model_bytes(stream) / 1048576d, 2);
            result["audioSeconds"] = seconds;
            result["steps"] = steps;
            result["stepBudgetMs"] = Math.Round(budget, 2);
            int sampled = NativeAudio.sep_split_p95_profile(stream, out var profile);
            double p95 = profile.TotalMs;
            result["stepP95Ms"] = Math.Round(p95, 2);
            if (sampled > 0)
            {
                result["profileWindowSteps"] = sampled;
                result["p95StepBreakdownMs"] = new {
                    cpuAnalysis = Math.Round(profile.AnalysisMs, 2),
                    inputPreparationAndUpload = Math.Round(profile.PrepareMs, 2),
                    vulkanGraphAndWait = Math.Round(profile.ComputeMs, 2),
                    outputReadback = Math.Round(profile.ReadbackMs, 2),
                    cpuApplyMasks = Math.Round(profile.MasksMs, 2),
                    cpuSynthesis = Math.Round(profile.SynthesisMs, 2),
                    outputPublishAndBookkeeping = Math.Round(profile.PublishMs, 2)
                };
            }
            if (steps > 0) result["computeRtf"] = Math.Round(NativeAudio.sep_split_total_ms(stream) / (steps * budget), 3);
            result["starvedFrames"] = starved;
            result["allFourStemsProducedAudio"] = producedAudio;
            bool withinBudget = sampled > 0 && p95 <= budget;
            result["p95WithinBudget"] = withinBudget;
            bool passed = producedAudio && steps > 0 && withinBudget && starved == 0;
            result["status"] = passed ? "passed" : "failed";
            exitCode = passed ? 0 : 1;
        }
        catch (Exception error)
        {
            bool unavailable = error is GpuUnavailableException;
            result["status"] = unavailable ? "no-discrete-gpu" : "failed";
            result["error"] = error.Message;
            exitCode = unavailable ? 2 : 1;
        }
        finally
        {
            if (stream != IntPtr.Zero) NativeAudio.sep_split_close(stream);
            if (tuning != null)
            {
                result["adapters"] = tuning.Adapters;
                result["profileTrials"] = tuning.Attempts;
                if (tuning.Selected != null) result["selectedProfile"] = tuning.Selected;
            }
        }
        try { File.WriteAllText(reportPath, JsonSerializer.Serialize(result, new JsonSerializerOptions { WriteIndented = true, PropertyNamingPolicy = JsonNamingPolicy.CamelCase })); }
        catch (IOException) { return 1; }
        catch (UnauthorizedAccessException) { return 1; }
        return exitCode;
    }
}
