using System.Drawing.Drawing2D;

namespace HowsGoin;

/// <summary>Pencere içindeki kilit ekranı: bulanık sayfa arka planı + şifre / Windows Hello kartı.</summary>
public sealed class LockOverlay : UserControl
{
    private readonly AppController app;
    private readonly Panel card = new();
    private readonly PictureBox logo = new();
    private readonly Label title = new();
    private readonly Label subtitle = new();
    private readonly TextBox password = new();
    private readonly Button unlockButton = new();
    private readonly Button helloButton = new();
    private readonly Button setupButton = new();
    private readonly LinkLabel forgot = new();
    private readonly Label error = new();
    private Image? backdrop;

    private static readonly Color CardColor = Color.FromArgb(235, 22, 32, 40);
    private static readonly Color Accent = Color.FromArgb(17, 169, 222);

    public LockOverlay(AppController app)
    {
        this.app = app;
        DoubleBuffered = true;
        SetStyle(ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint, true);
        BackColor = Color.FromArgb(17, 27, 33);

        card.Size = new Size(380, 400);
        card.BackColor = Color.FromArgb(28, 38, 46);
        card.Paint += (_, e) =>
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        };

        logo.Image = Assets.Logo;
        logo.SizeMode = PictureBoxSizeMode.Zoom;
        logo.Size = new Size(84, 84);
        logo.BackColor = Color.Transparent;

        title.Text = "WhatsApp kilitli";
        title.ForeColor = Color.White;
        title.Font = new Font("Segoe UI Semibold", 17f);
        title.AutoSize = false;
        title.TextAlign = ContentAlignment.MiddleCenter;

        subtitle.ForeColor = Color.FromArgb(185, 200, 210);
        subtitle.Font = new Font("Segoe UI", 10f);
        subtitle.AutoSize = false;
        subtitle.TextAlign = ContentAlignment.MiddleCenter;

        password.UseSystemPasswordChar = true;
        password.PlaceholderText = "Şifre";
        password.Font = new Font("Segoe UI", 12f);
        password.BorderStyle = BorderStyle.FixedSingle;
        password.BackColor = Color.FromArgb(42, 55, 65);
        password.ForeColor = Color.White;
        password.KeyDown += (_, e) =>
        {
            if (e.KeyCode == Keys.Enter) { e.SuppressKeyPress = true; Submit(); }
        };

        StyleButton(unlockButton, "Kilidi Aç", primary: true);
        unlockButton.Click += (_, _) => Submit();
        StyleButton(helloButton, "Windows Hello", primary: false);
        helloButton.Click += async (_, _) => await app.UnlockWithHelloAsync();
        StyleButton(setupButton, "Şifre Belirle…", primary: true);
        setupButton.Click += (_, _) => app.ShowPasswordForm(PasswordForm.Mode.Create);

        forgot.Text = "Şifremi unuttum";
        forgot.LinkColor = Color.FromArgb(150, 170, 180);
        forgot.ActiveLinkColor = Color.White;
        forgot.Font = new Font("Segoe UI", 9f);
        forgot.TextAlign = ContentAlignment.MiddleCenter;
        forgot.AutoSize = false;
        forgot.LinkClicked += async (_, _) => await app.ForgotPasswordAsync();

        error.ForeColor = Color.FromArgb(255, 120, 120);
        error.Font = new Font("Segoe UI Semibold", 9.5f);
        error.AutoSize = false;
        error.TextAlign = ContentAlignment.MiddleCenter;

        card.Controls.AddRange(new Control[] { logo, title, subtitle, password, unlockButton, helloButton, setupButton, error, forgot });
        Controls.Add(card);
        Layout += (_, _) => LayoutCard();
        Refresh(true);
    }

    private static void StyleButton(Button b, string text, bool primary)
    {
        b.Text = text;
        b.FlatStyle = FlatStyle.Flat;
        b.FlatAppearance.BorderSize = primary ? 0 : 1;
        b.FlatAppearance.BorderColor = Color.FromArgb(80, 100, 112);
        b.BackColor = primary ? Accent : Color.FromArgb(42, 55, 65);
        b.ForeColor = Color.White;
        b.Font = new Font("Segoe UI Semibold", 10f);
        b.Cursor = Cursors.Hand;
        b.Height = 36;
    }

    private void LayoutCard()
    {
        card.Left = (Width - card.Width) / 2;
        card.Top = Math.Max(10, (Height - card.Height) / 2);
        var w = card.Width - 64;
        var x = 32;
        var y = 26;
        logo.Location = new Point((card.Width - logo.Width) / 2, y); y += logo.Height + 12;
        title.SetBounds(x, y, w, 34); y += 36;
        subtitle.SetBounds(x, y, w, 22); y += 34;
        password.SetBounds(x, y, w, 30); y += password.Height + 14;
        if (helloButton.Visible)
        {
            helloButton.SetBounds(x, y, (w - 10) / 2, 36);
            unlockButton.SetBounds(x + (w + 10) / 2, y, (w - 10) / 2, 36);
        }
        else unlockButton.SetBounds(x, y, w, 36);
        setupButton.SetBounds(x, y, w, 36);
        y += 46;
        error.SetBounds(x, y, w, 20); y += 22;
        forgot.SetBounds(x, y, w, 20);
        card.Region = RoundedRegion(card.ClientRectangle, 18);
    }

    private static Region RoundedRegion(Rectangle r, int radius)
    {
        using var path = new GraphicsPath();
        var d = radius * 2;
        path.AddArc(r.X, r.Y, d, d, 180, 90);
        path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return new Region(path);
    }

    /// <summary>Şifre / Hello / kurulum düğmelerini duruma göre gösterir.</summary>
    public void Refresh(bool helloEnabled)
    {
        var hasPassword = PasswordStore.HasPassword;
        password.Visible = hasPassword;
        unlockButton.Visible = hasPassword;
        helloButton.Visible = hasPassword && helloEnabled;
        forgot.Visible = hasPassword;
        setupButton.Visible = !hasPassword;
        subtitle.Text = hasPassword ? "Devam etmek için şifreni gir" : "Önce bir HowsGoin şifresi belirle";
        LayoutCard();
    }

    public void FocusPassword()
    {
        if (password.Visible) { password.Focus(); password.Select(); }
    }

    public void SetBackdrop(Image? image)
    {
        backdrop?.Dispose();
        backdrop = image;
        Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        if (backdrop != null)
        {
            // "cover" ölçekleme
            var scale = Math.Max((float)Width / backdrop.Width, (float)Height / backdrop.Height);
            var w = backdrop.Width * scale;
            var h = backdrop.Height * scale;
            e.Graphics.InterpolationMode = InterpolationMode.HighQualityBilinear;
            e.Graphics.DrawImage(backdrop, (Width - w) / 2, (Height - h) / 2, w, h);
        }
        using var dim = new SolidBrush(Color.FromArgb(backdrop != null ? 110 : 255, 17, 27, 33));
        e.Graphics.FillRectangle(dim, ClientRectangle);
    }

    private void Submit()
    {
        var pw = password.Text;
        password.Clear();
        if (pw.Length == 0) return;
        switch (app.UnlockWithPassword(pw, out var wait))
        {
            case UnlockResult.Success:
                error.Text = "";
                break;
            case UnlockResult.Wrong:
                error.Text = app.RemainingAttempts > 0 ? $"Hatalı şifre ({app.RemainingAttempts} deneme hakkı kaldı)" : "Hatalı şifre";
                Shake();
                break;
            case UnlockResult.LockedOut:
                error.Text = $"Çok fazla hatalı deneme. {Math.Ceiling(wait.TotalSeconds)} sn bekle.";
                Shake();
                break;
            case UnlockResult.NoPassword:
                Refresh(Settings.Current.UseHello);
                break;
        }
    }

    private async void Shake()
    {
        var left = card.Left;
        foreach (var dx in new[] { -10, 10, -8, 8, -4, 4, 0 })
        {
            card.Left = left + dx;
            await Task.Delay(35);
        }
        card.Left = left;
    }
}
