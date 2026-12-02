using Microsoft.Win32;

namespace HowsGoin;

public enum UnlockResult { Success, Wrong, LockedOut, NoPassword }

/// <summary>
/// Uygulamanın merkezi: kilit durumu, otomatik kilit tetikleyicileri, tepsi simgesi, kısayollar.
/// </summary>
public sealed class AppController : ApplicationContext
{
    public static AppController Shared { get; private set; } = null!;

    public bool IsLocked { get; private set; }
    /// <summary>WhatsApp Web'de arama sürüyor: odak kaybı ve hareketsizlik kilidi beklemede.</summary>
    public bool InCall { get; private set; }
    public event Action? StateChanged;

    private readonly MainForm window;
    private readonly NotifyIcon tray;
    private readonly HotKeys hotKeys = new();
    private readonly System.Windows.Forms.Timer idleTimer = new() { Interval = 5000 };
    private readonly System.Windows.Forms.Timer focusTimer = new();
    private PasswordForm? passwordForm;
    private SettingsForm? settingsForm;

    private int failedAttempts;
    private DateTime? lockoutUntil;
    private const int FreeAttempts = 5;
    private bool helloInFlight;
    private DateTime lastAutoHello = DateTime.MinValue;

    public AppController(bool background)
    {
        Shared = this;
        window = new MainForm(this);

        tray = new NotifyIcon
        {
            Icon = Assets.Icon,
            Text = "HowsGoin",
            Visible = true,
            ContextMenuStrip = new ContextMenuStrip(),
        };
        tray.ContextMenuStrip.Opening += (_, _) => BuildTrayMenu();
        tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) ShowWindow(); };

        hotKeys.Register(1, Keys.L, () => Lock("manual"));
        hotKeys.Register(2, Keys.B, TogglePrivacyBlur);

        idleTimer.Tick += (_, _) => CheckIdle();
        idleTimer.Start();
        focusTimer.Tick += (_, _) =>
        {
            focusTimer.Stop();
            if (!window.IsForeground && !InCall) Lock("focusLoss");
        };

        SystemEvents.PowerModeChanged += OnPowerModeChanged;
        SystemEvents.SessionSwitch += OnSessionSwitch;
        Settings.Changed += () => { ApplyStartup(); window.Apply(); };
        ApplyStartup();

        Lock("startup");
        if (!background && Settings.Current.OpenWindowOnStart) ShowWindow();
        if (!PasswordStore.HasPassword) ShowPasswordForm(PasswordForm.Mode.Create);
        UpdateTray();
    }

    // ---------------------------------------------------------------- Kilitle / aç

    public void Lock(string reason)
    {
        focusTimer.Stop();
        if (IsLocked) return;
        if (!PasswordStore.HasPassword)
        {
            if (reason == "manual") ShowPasswordForm(PasswordForm.Mode.Create);
            return;
        }
        IsLocked = true;
        Changed();
    }

    public void Unlock()
    {
        if (!IsLocked) return;
        IsLocked = false;
        failedAttempts = 0;
        lockoutUntil = null;
        Changed();
        // Kilit açıldıktan sonra pencere önde değilse odak kaybı sayacını başlat.
        if (!window.IsForeground) WindowDeactivated();
    }

    private void Changed()
    {
        window.Apply();
        UpdateTray();
        StateChanged?.Invoke();
    }

    public UnlockResult CheckPassword(string password, out TimeSpan wait)
    {
        wait = TimeSpan.Zero;
        if (!PasswordStore.HasPassword) return UnlockResult.NoPassword;
        if (lockoutUntil is { } until && until > DateTime.Now) { wait = until - DateTime.Now; return UnlockResult.LockedOut; }
        if (PasswordStore.Verify(password))
        {
            failedAttempts = 0;
            lockoutUntil = null;
            return UnlockResult.Success;
        }
        failedAttempts++;
        if (failedAttempts >= FreeAttempts)
        {
            wait = TimeSpan.FromSeconds(Math.Min(30 * Math.Pow(2, failedAttempts - FreeAttempts), 15 * 60));
            lockoutUntil = DateTime.Now + wait;
            return UnlockResult.LockedOut;
        }
        return UnlockResult.Wrong;
    }

    public int RemainingAttempts => Math.Max(0, FreeAttempts - failedAttempts);

    public UnlockResult UnlockWithPassword(string password, out TimeSpan wait)
    {
        var r = CheckPassword(password, out wait);
        if (r == UnlockResult.Success) Unlock();
        return r;
    }

    public async Task UnlockWithHelloAsync()
    {
        if (helloInFlight || !Settings.Current.UseHello) return;
        helloInFlight = true;
        try
        {
            if (await Auth.HelloAvailableAsync() && await Auth.HelloAsync(window.Handle, "WhatsApp kilidini açmak için"))
                Unlock();
        }
        finally
        {
            helloInFlight = false;
            lastAutoHello = DateTime.Now;
            window.Apply();
        }
    }

    public async Task ForgotPasswordAsync()
    {
        if (await Auth.OwnerAsync(window, "HowsGoin şifresini sıfırlamak için"))
        {
            Unlock();
            ShowPasswordForm(PasswordForm.Mode.Reset);
        }
    }

    /// <summary>Menü işlemleri (çıkış, ayarlar, kilidi aç) için doğrulama.</summary>
    public async Task<bool> RequireAuthAsync(string reason)
    {
        if (!PasswordStore.HasPassword) return true;
        if (Settings.Current.UseHello && await Auth.HelloAvailableAsync() && await Auth.HelloAsync(window.Handle, reason))
            return true;
        var pw = PromptForm.Ask(null, "HowsGoin", char.ToUpper(reason[0]) + reason[1..] + ".", "HowsGoin şifresi");
        if (pw == null) return false;
        switch (CheckPassword(pw, out var wait))
        {
            case UnlockResult.Success:
            case UnlockResult.NoPassword:
                return true;
            case UnlockResult.LockedOut:
                MessageBox.Show($"Çok fazla hatalı deneme. {Math.Ceiling(wait.TotalSeconds)} sn bekleyin.", "HowsGoin",
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return false;
            default:
                MessageBox.Show("Hatalı şifre.", "HowsGoin", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return false;
        }
    }

    // ---------------------------------------------------------------- Otomatik kilit

    public void WindowActivated()
    {
        focusTimer.Stop();
        if (IsLocked && Settings.Current.UseHello && Settings.Current.AutoHello && !helloInFlight
            && DateTime.Now - lastAutoHello > TimeSpan.FromSeconds(15))
        {
            lastAutoHello = DateTime.Now;
            _ = UnlockWithHelloAsync();
        }
    }

    /// <summary>Arama başladı/bitti. Arama sürerken otomatik kilit yok; bitince odak yeniden değerlendirilir.</summary>
    public void SetInCall(bool value)
    {
        if (value == InCall) return;
        InCall = value;
        if (value) focusTimer.Stop();
        window.Apply();
        if (!value && !window.IsForeground) WindowDeactivated();
    }

    public void WindowDeactivated()
    {
        if (IsLocked || InCall || !Settings.Current.LockOnFocusLoss || !window.Visible) return;
        var delay = Math.Max(0, Settings.Current.FocusLossDelay);
        if (delay == 0) { Lock("focusLoss"); return; }
        focusTimer.Stop();
        focusTimer.Interval = delay * 1000;
        focusTimer.Start();
    }

    private void CheckIdle()
    {
        var minutes = Settings.Current.IdleMinutes;
        if (IsLocked || InCall || minutes <= 0) return;
        if (Native.IdleTime() >= TimeSpan.FromMinutes(minutes)) Lock("idle");
    }

    private void OnPowerModeChanged(object? sender, PowerModeChangedEventArgs e)
    {
        if (e.Mode == PowerModes.Suspend && Settings.Current.LockOnSleep) Invoke(() => Lock("sleep"));
    }

    private void OnSessionSwitch(object? sender, SessionSwitchEventArgs e)
    {
        if (!Settings.Current.LockOnSleep) return;
        if (e.Reason is SessionSwitchReason.SessionLock or SessionSwitchReason.ConsoleDisconnect
            or SessionSwitchReason.RemoteDisconnect or SessionSwitchReason.SessionLogoff)
            Invoke(() => Lock("screenLock"));
    }

    private void Invoke(Action a)
    {
        if (window.IsHandleCreated && window.InvokeRequired) window.BeginInvoke(a); else a();
    }

    // ---------------------------------------------------------------- Pencereler ve tepsi

    public void ShowWindow() => window.ShowAndActivate();

    public void TogglePrivacyBlur()
    {
        Settings.Current.PrivacyBlur = !Settings.Current.PrivacyBlur;
        Settings.Save();
        UpdateTray();
    }

    public void ShowPasswordForm(PasswordForm.Mode mode)
    {
        passwordForm?.Close();
        passwordForm = new PasswordForm(mode);
        passwordForm.FormClosed += (_, _) => { passwordForm = null; UpdateTray(); };
        passwordForm.Show();
        passwordForm.Activate();
    }

    private async void OpenSettings()
    {
        if (IsLocked && !await RequireAuthAsync("HowsGoin ayarlarını açmak için")) return;
        if (settingsForm == null || settingsForm.IsDisposed)
        {
            settingsForm = new SettingsForm();
            settingsForm.Show();
        }
        settingsForm.Activate();
    }

    private async void UnlockFromMenu()
    {
        if (await RequireAuthAsync("WhatsApp kilidini açmak için")) Unlock();
    }

    private async void Quit()
    {
        if (!await RequireAuthAsync("HowsGoin'u kapatmak için")) return;
        hotKeys.Dispose();
        SystemEvents.PowerModeChanged -= OnPowerModeChanged;
        SystemEvents.SessionSwitch -= OnSessionSwitch;
        tray.Visible = false;
        tray.Dispose();
        window.AllowClose();
        Application.Exit();
    }

    private void UpdateTray()
    {
        tray.Text = !PasswordStore.HasPassword ? "HowsGoin: şifre belirlenmedi"
            : IsLocked ? "HowsGoin: WhatsApp kilitli" : "HowsGoin: WhatsApp açık";
    }

    private void BuildTrayMenu()
    {
        var m = tray.ContextMenuStrip!;
        m.Items.Clear();
        var hasPassword = PasswordStore.HasPassword;
        m.Items.Add(new ToolStripMenuItem(!hasPassword ? "Şifre belirlenmedi" : IsLocked ? "WhatsApp kilitli" : "WhatsApp açık") { Enabled = false });
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("WhatsApp Web'i Aç", null, (_, _) => ShowWindow());
        m.Items.Add(new ToolStripSeparator());
        if (!hasPassword)
        {
            m.Items.Add("Şifre Belirle…", null, (_, _) => ShowPasswordForm(PasswordForm.Mode.Create));
        }
        else
        {
            if (IsLocked) m.Items.Add("Kilidi Aç…", null, (_, _) => UnlockFromMenu());
            else m.Items.Add(new ToolStripMenuItem("Şimdi Kilitle", null, (_, _) => Lock("manual")) { ShortcutKeyDisplayString = "Ctrl+Alt+Shift+L" });
            m.Items.Add(new ToolStripMenuItem("Sohbetleri Bulanıklaştır", null, (_, _) => TogglePrivacyBlur())
            {
                Checked = Settings.Current.PrivacyBlur,
                ShortcutKeyDisplayString = "Ctrl+Alt+Shift+B",
            });
            m.Items.Add("Şifreyi Değiştir…", null, (_, _) => ShowPasswordForm(PasswordForm.Mode.Change));
        }
        m.Items.Add("Ayarlar…", null, (_, _) => OpenSettings());
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("HowsGoin'tan Çık", null, (_, _) => Quit());
    }

    /// <summary>"Windows açılışında başlat" — HKCU\...\Run kaydı.</summary>
    private static void ApplyStartup()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", writable: true);
            if (key == null) return;
            if (Settings.Current.StartWithWindows)
                key.SetValue("HowsGoin", $"\"{Environment.ProcessPath}\" --background");
            else
                key.DeleteValue("HowsGoin", throwOnMissingValue: false);
        }
        catch { /* kayıt defteri erişilemiyorsa yok say */ }
    }
}
