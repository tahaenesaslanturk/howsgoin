using System.Runtime.InteropServices;
using Windows.Security.Credentials.UI;

namespace HowsGoin;

/// <summary>Windows Hello (yüz, parmak izi, PIN) ve Windows hesap şifresi doğrulaması.</summary>
public static class Auth
{
    public static async Task<bool> HelloAvailableAsync()
    {
        try { return await UserConsentVerifier.CheckAvailabilityAsync() == UserConsentVerifierAvailability.Available; }
        catch { return false; }
    }

    /// <summary>Windows Hello iletişim kutusunu verilen pencerenin üstünde açar.</summary>
    public static async Task<bool> HelloAsync(IntPtr owner, string message)
    {
        try
        {
            var r = await UserConsentVerifierInterop.RequestVerificationForWindowAsync(owner, message);
            return r == UserConsentVerificationResult.Verified;
        }
        catch
        {
            try { return await UserConsentVerifier.RequestVerificationAsync(message) == UserConsentVerificationResult.Verified; }
            catch { return false; }
        }
    }

    /// <summary>
    /// Bilgisayar sahibi doğrulaması (şifre belirleme/sıfırlama için): önce Windows Hello,
    /// yoksa Windows hesap şifresi.
    /// </summary>
    public static async Task<bool> OwnerAsync(IWin32Window owner, string message)
    {
        if (await HelloAvailableAsync()) return await HelloAsync(owner.Handle, message);
        var pw = PromptForm.Ask(owner, "Windows hesabını doğrula", $"{message}. Windows oturum şifreni gir.", "Windows şifresi");
        return pw != null && VerifyWindowsPassword(pw);
    }

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool LogonUser(string user, string? domain, string password, int logonType, int provider, out IntPtr token);

    [DllImport("kernel32.dll")]
    private static extern bool CloseHandle(IntPtr handle);

    private static bool VerifyWindowsPassword(string password)
    {
        const int LOGON32_LOGON_INTERACTIVE = 2, LOGON32_PROVIDER_DEFAULT = 0;
        if (LogonUser(Environment.UserName, Environment.UserDomainName, password, LOGON32_LOGON_INTERACTIVE, LOGON32_PROVIDER_DEFAULT, out var token))
        {
            CloseHandle(token);
            return true;
        }
        return false;
    }
}

/// <summary>Son kullanıcı girdisinden bu yana geçen süre ve global kısayollar için Win32 yardımcıları.</summary>
internal static class Native
{
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }

    [DllImport("user32.dll")]
    private static extern bool GetLastInputInfo(ref LASTINPUTINFO info);

    public static TimeSpan IdleTime()
    {
        var info = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        if (!GetLastInputInfo(ref info)) return TimeSpan.Zero;
        return TimeSpan.FromMilliseconds(unchecked((uint)Environment.TickCount - info.dwTime));
    }

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint modifiers, uint vk);

    [DllImport("user32.dll")]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);
}

/// <summary>Ctrl+Alt+Shift+L / Ctrl+Alt+Shift+B global kısayolları.</summary>
internal sealed class HotKeys : NativeWindow, IDisposable
{
    private const int WM_HOTKEY = 0x0312;
    private const uint MOD_ALT = 1, MOD_CONTROL = 2, MOD_SHIFT = 4, MOD_NOREPEAT = 0x4000;
    private readonly Dictionary<int, Action> handlers = new();

    public HotKeys() => CreateHandle(new CreateParams());

    public bool Register(int id, Keys key, Action handler)
    {
        handlers[id] = handler;
        return Native.RegisterHotKey(Handle, id, MOD_CONTROL | MOD_ALT | MOD_SHIFT | MOD_NOREPEAT, (uint)key);
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_HOTKEY && handlers.TryGetValue(m.WParam.ToInt32(), out var h)) h();
        base.WndProc(ref m);
    }

    public void Dispose()
    {
        foreach (var id in handlers.Keys) Native.UnregisterHotKey(Handle, id);
        DestroyHandle();
    }
}
