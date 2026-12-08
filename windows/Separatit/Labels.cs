using System.Reflection;
using System.Text.Json;

namespace Separatit;

internal sealed class Labels
{
    internal static readonly (string Code, string Name)[] Languages =
        [("en", "English"), ("zh-Hans", "简体中文"), ("zh-Hant", "繁體中文"), ("ja", "日本語"),
         ("ko", "한국어"), ("es", "Español"), ("fr", "Français"), ("de", "Deutsch")];
    private static readonly Dictionary<string, Dictionary<string, string>> Translations = Load();
    internal string Code { get; set; } = "en";

    // The saved interface language; before the first launch, the Windows display language when Separatit has it.
    internal static string Preferred() => MixerWindow.SavedLanguage() ?? SystemLanguage();

    internal static string SystemLanguage()
    {
        var culture = System.Globalization.CultureInfo.CurrentUICulture;
        var code = culture.TwoLetterISOLanguageName;
        if (code == "zh")
            return culture.Name.StartsWith("zh-Hant") || culture.Name is "zh-TW" or "zh-HK" or "zh-MO" ? "zh-Hant" : "zh-Hans";
        return Languages.Any(language => language.Code == code) ? code : "en";
    }

    internal string Get(string key, params object[] args)
    {
        var text = Translations.GetValueOrDefault(Code)?.GetValueOrDefault(key) ??
            Translations["en"].GetValueOrDefault(key) ?? key;
        return args.Length == 0 ? text : string.Format(text, args);
    }

    private static Dictionary<string, Dictionary<string, string>> Load()
    {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Separatit.Assets.Strings.json")!;
        return JsonSerializer.Deserialize<Dictionary<string, Dictionary<string, string>>>(stream)!;
    }
}
