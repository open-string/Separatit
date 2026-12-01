using System.Reflection;
using System.Text.Json;

namespace Seperatit;

internal sealed class Labels
{
    internal static readonly (string Code, string Name)[] Languages =
        [("en", "English"), ("zh-Hans", "简体中文"), ("zh-Hant", "繁體中文"), ("ja", "日本語"),
         ("ko", "한국어"), ("es", "Español"), ("fr", "Français"), ("de", "Deutsch")];
    private static readonly Dictionary<string, Dictionary<string, string>> Translations = Load();
    internal string Code { get; set; } = "en";

    internal string Get(string key, params object[] args)
    {
        var text = Translations.GetValueOrDefault(Code)?.GetValueOrDefault(key) ??
            Translations["en"].GetValueOrDefault(key) ?? key;
        return args.Length == 0 ? text : string.Format(text, args);
    }

    private static Dictionary<string, Dictionary<string, string>> Load()
    {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Seperatit.Assets.Strings.json")!;
        return JsonSerializer.Deserialize<Dictionary<string, Dictionary<string, string>>>(stream)!;
    }
}
