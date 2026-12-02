using System.Diagnostics;
using System.Text.Json;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace HowsGoin;

/// <summary>
/// WhatsApp Web penceresi (WebView2 / Edge motoru). Gizlilik bulanıklığı sayfanın içinde CSS ile
/// öğelerin kendisine uygulanır; kilit ekranı pencerenin üstünde yerel olarak çizilir.
/// </summary>
public sealed class MainForm : Form
{
    private static readonly Uri Home = new("https://web.whatsapp.com/");

    private readonly AppController app;
    private readonly WebView2 web = new() { Dock = DockStyle.Fill };
    private readonly LockOverlay overlay;
    private bool ready;
    private bool allowClose;
    private string? lastState;
    private bool? lastActive;
    private bool wasLocked;

    public MainForm(AppController app)
    {
        this.app = app;
        Text = "HowsGoin";
        Icon = Assets.Icon;
        StartPosition = FormStartPosition.CenterScreen;
        Size = new Size(1200, 820);
        MinimumSize = new Size(760, 520);
        Font = new Font("Segoe UI", 9.5f);
        BackColor = Color.FromArgb(17, 27, 33);

        overlay = new LockOverlay(app) { Dock = DockStyle.Fill, Visible = false };
        Controls.Add(overlay);
        Controls.Add(web);
        overlay.BringToFront();

        Load += async (_, _) => await InitWebAsync();
        Activated += (_, _) => { Apply(); app.WindowActivated(); };
        Deactivate += (_, _) => { Apply(); app.WindowDeactivated(); };
        Resize += (_, _) => Apply();
        VisibleChanged += (_, _) => Apply();
        FormClosing += (_, e) =>
        {
            // Kapatma düğmesi pencereyi gizler; HowsGoin tepside çalışmaya devam eder.
            if (allowClose || e.CloseReason == CloseReason.WindowsShutDown) return;
            e.Cancel = true;
            Hide();
            app.WindowDeactivated();
        };
    }

    public void AllowClose() { allowClose = true; Close(); }

    /// <summary>Pencere şu an önde ve görünür mü?</summary>
    public bool IsForeground => Visible && WindowState != FormWindowState.Minimized && ActiveForm == this;

    public void ShowAndActivate()
    {
        if (!Visible) Show();
        if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
        Activate();
        Native.SetForegroundWindow(Handle);
        Apply();
    }

    private async Task InitWebAsync()
    {
        try
        {
            var dataDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "HowsGoin", "WebView2");
            var env = await CoreWebView2Environment.CreateAsync(null, dataDir);
            await web.EnsureCoreWebView2Async(env);
        }
        catch (Exception ex)
        {
            MessageBox.Show(this,
                "WebView2 başlatılamadı. Microsoft Edge WebView2 Runtime yüklü olmalı:\nhttps://go.microsoft.com/fwlink/p/?LinkId=2124703\n\n" + ex.Message,
                "HowsGoin", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return;
        }

        var core = web.CoreWebView2;
        core.Settings.AreDevToolsEnabled = false;
        core.Settings.IsStatusBarEnabled = false;
        core.Settings.IsGeneralAutofillEnabled = false;
        core.Settings.IsPasswordAutosaveEnabled = false;

        var s = Settings.Current;
        await core.AddScriptToExecuteOnDocumentCreatedAsync(WebAssets.Bootstrap(s.Attributes(app.IsLocked), s.ClampedBlur, active: false));

        // Mesajlardaki bağlantılar varsayılan tarayıcıda
        core.NewWindowRequested += (_, e) => { e.Handled = true; OpenExternal(e.Uri); };
        core.NavigationStarting += (_, e) =>
        {
            if (Uri.TryCreate(e.Uri, UriKind.Absolute, out var u) && (u.Scheme == "http" || u.Scheme == "https") && !IsWhatsAppHost(u))
            {
                e.Cancel = true;
                OpenExternal(e.Uri);
                return;
            }
            app.SetInCall(false); // sayfa yeniden yüklenirse arama biter
        };
        // Sesli mesaj / aramalar yalnızca WhatsApp için; web bildirimleri kapalı (bildirimler telefona gelir)
        core.PermissionRequested += (_, e) =>
        {
            var fromWa = Uri.TryCreate(e.Uri, UriKind.Absolute, out var u) && IsWhatsAppHost(u);
            e.State = e.PermissionKind switch
            {
                CoreWebView2PermissionKind.Microphone or CoreWebView2PermissionKind.Camera or CoreWebView2PermissionKind.ClipboardRead
                    => fromWa ? CoreWebView2PermissionState.Allow : CoreWebView2PermissionState.Deny,
                CoreWebView2PermissionKind.Notifications => CoreWebView2PermissionState.Deny,
                _ => CoreWebView2PermissionState.Default,
            };
        };
        // Sayfa, arama başlayınca/bitince bildirir (mikrofon/kamera açık ya da WebRTC bağlantısı kurulu).
        core.WebMessageReceived += (_, e) =>
        {
            if (!Uri.TryCreate(e.Source, UriKind.Absolute, out var src) || src.Host != "web.whatsapp.com") return;
            try
            {
                using var doc = JsonDocument.Parse(e.TryGetWebMessageAsString());
                if (doc.RootElement.TryGetProperty("call", out var c) && c.ValueKind is JsonValueKind.True or JsonValueKind.False)
                    app.SetInCall(c.GetBoolean());
            }
            catch { }
        };
        core.NavigationCompleted += (_, _) => { lastState = null; lastActive = null; Apply(); };
        core.ProcessFailed += (_, e) =>
        {
            if (e.ProcessFailedKind is CoreWebView2ProcessFailedKind.RenderProcessExited or CoreWebView2ProcessFailedKind.RenderProcessUnresponsive)
                core.Reload();
        };

        core.Navigate(Home.ToString());
        ready = true;
        Apply();
    }

    private static bool IsWhatsAppHost(Uri u)
    {
        var h = u.Host.ToLowerInvariant();
        return h == "web.whatsapp.com" || h.EndsWith(".whatsapp.com") || h.EndsWith(".whatsapp.net");
    }

    private static void OpenExternal(string url)
    {
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
    }

    /// <summary>Ayarları, kilit durumunu ve görünürlüğü sayfaya uygular (yalnızca değiştiyse).</summary>
    public void Apply()
    {
        if (IsDisposed) return;
        var locked = app.IsLocked;

        overlay.Visible = locked;
        web.Enabled = !locked; // kilitliyken klavye/fare WhatsApp'a ulaşmaz
        if (locked)
        {
            overlay.BringToFront();
            overlay.Refresh(Settings.Current.UseHello);
            if (ActiveForm == this) overlay.FocusPassword();
        }

        if (!ready) return;
        var core = web.CoreWebView2;

        // Pencere önde ve kilit açıkken "aktif"; aksi halde WhatsApp'a görünmez → bildirimler telefona düşer.
        // Arama sürerken sayfa hep "görünür" kalır; yoksa arama düşebilir.
        var active = (!locked && IsForeground) || app.InCall;
        if (active != lastActive)
        {
            lastActive = active;
            _ = core.ExecuteScriptAsync($"window.__wl && window.__wl.setActive({(active ? "true" : "false")});");
        }

        var s = Settings.Current;
        var attrs = s.Attributes(locked);
        var state = attrs + "|" + s.ClampedBlur;
        if (state != lastState)
        {
            lastState = state;
            _ = core.ExecuteScriptAsync($"window.__wl && window.__wl.set({JsonSerializer.Serialize(attrs)}, {s.ClampedBlur});");
        }

        // Kilitlenince: sayfa CSS ile bulanıklaştıktan sonra kilit ekranının arka planı olarak al.
        if (locked && !wasLocked) _ = CaptureLockedBackgroundAsync();
        if (!locked) overlay.SetBackdrop(null);
        wasLocked = locked;
    }

    private async Task CaptureLockedBackgroundAsync()
    {
        try
        {
            await Task.Delay(250);
            if (!app.IsLocked || !ready) return;
            using var ms = new MemoryStream();
            await web.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png, ms);
            ms.Position = 0;
            if (app.IsLocked) overlay.SetBackdrop(Image.FromStream(ms));
        }
        catch { /* düz koyu arka plan kalır */ }
    }
}
