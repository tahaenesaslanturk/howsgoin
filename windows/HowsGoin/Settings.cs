using System.Text.Json;

namespace HowsGoin;

/// <summary>Kullanıcı ayarları: %APPDATA%\HowsGoin\settings.json</summary>
public sealed class Settings
{
    // Kilit
    public bool LockOnFocusLoss { get; set; } = true;
    public int FocusLossDelay { get; set; } = 10;
    public int IdleMinutes { get; set; } = 5;
    public bool LockOnSleep { get; set; } = true;
    public bool UseHello { get; set; } = true;
    public bool AutoHello { get; set; } = true;

    // Sohbet gizliliği
    public bool PrivacyBlur { get; set; } = true;
    public bool BlurMessages { get; set; } = true;
    public bool BlurPreviews { get; set; } = true;
    public bool BlurMedia { get; set; } = true;
    public bool BlurNames { get; set; } = true;
    public bool BlurPhotos { get; set; } = true;
    public bool BlurComposer { get; set; } = false;
    public int BlurRadius { get; set; } = 8;
    public bool RevealOnHover { get; set; } = true;
    public bool NoDelay { get; set; } = false;
    public bool RevealAllOnAppHover { get; set; } = false;
    public bool RevealWithCtrl { get; set; } = true;

    // Genel
    public bool StartWithWindows { get; set; } = true;
    public bool OpenWindowOnStart { get; set; } = true;

    public static string Folder { get; } =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "HowsGoin");
    private static string FilePath => Path.Combine(Folder, "settings.json");

    public static Settings Current { get; private set; } = Load();
    public static event Action? Changed;

    private static Settings Load()
    {
        try
        {
            if (File.Exists(FilePath))
                return JsonSerializer.Deserialize<Settings>(File.ReadAllText(FilePath)) ?? new Settings();
        }
        catch { /* bozuk dosya: varsayılanlar */ }
        return new Settings();
    }

    public static void Save()
    {
        try
        {
            Directory.CreateDirectory(Folder);
            var tmp = FilePath + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(Current, new JsonSerializerOptions { WriteIndented = true }));
            File.Move(tmp, FilePath, overwrite: true);
        }
        catch { /* yazılamazsa bellekteki ayarlar geçerli kalır */ }
        Changed?.Invoke();
    }

    public int ClampedBlur => Math.Clamp(BlurRadius, 2, 20);

    /// <summary>Sayfadaki &lt;html data-wl="…"&gt; belirteçleri (shared/web/bootstrap.js ile aynı).</summary>
    public string Attributes(bool locked)
    {
        var a = new List<string>();
        if (PrivacyBlur) a.Add("on");
        if (BlurMessages) a.Add("msg");
        if (BlurPreviews) a.Add("preview");
        if (BlurNames) a.Add("name");
        if (BlurPhotos) a.Add("photo");
        if (BlurComposer) a.Add("input");
        if (BlurMedia) a.Add("media");
        if (RevealOnHover) a.Add("hover");
        if (NoDelay) a.Add("nodelay");
        if (RevealAllOnAppHover) a.Add("apphover");
        if (RevealWithCtrl) a.Add("ctrlreveal");
        if (locked) a.Add("locked");
        return string.Join(' ', a);
    }
}
