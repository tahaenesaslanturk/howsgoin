namespace HowsGoin;

/// <summary>Ayarlar penceresi — her değişiklik anında kaydedilir ve uygulanır.</summary>
public sealed class SettingsForm : Form
{
    private readonly FlowLayoutPanel root = new()
    {
        FlowDirection = FlowDirection.TopDown,
        WrapContents = false,
        AutoScroll = true,
        Dock = DockStyle.Fill,
        Padding = new Padding(18, 12, 18, 18),
    };

    public SettingsForm()
    {
        var s = Settings.Current;
        Text = "HowsGoin Ayarları";
        Icon = Assets.Icon;
        StartPosition = FormStartPosition.CenterScreen;
        Size = new Size(540, 760);
        MinimumSize = new Size(480, 400);
        Font = new Font("Segoe UI", 9.75f);
        Controls.Add(root);

        Header("Sohbet gizliliği");
        var on = Check("Bulanıklaştırmayı etkinleştir", s.PrivacyBlur, v => s.PrivacyBlur = v);
        var subs = new[]
        {
            Check("Sohbetteki mesajlar", s.BlurMessages, v => s.BlurMessages = v, indent: true),
            Check("Son mesaj önizlemeleri", s.BlurPreviews, v => s.BlurPreviews = v, indent: true),
            Check("Medya (fotoğraf, video, sesli mesaj, belge)", s.BlurMedia, v => s.BlurMedia = v, indent: true),
            Check("Kişi ve grup adları", s.BlurNames, v => s.BlurNames = v, indent: true),
            Check("Profil fotoğrafları", s.BlurPhotos, v => s.BlurPhotos = v, indent: true),
            Check("Mesaj yazma alanı", s.BlurComposer, v => s.BlurComposer = v, indent: true),
        };
        void SyncEnabled() { foreach (var c in subs) c.Enabled = on.Checked; }
        on.CheckedChanged += (_, _) => SyncEnabled();
        SyncEnabled();

        var blurLabel = new Label { AutoSize = true, Margin = new Padding(3, 10, 3, 0) };
        var blur = new TrackBar { Minimum = 2, Maximum = 20, Value = s.ClampedBlur, TickFrequency = 2, Width = 320 };
        void BlurText() => blurLabel.Text = $"Bulanıklık miktarı: {blur.Value} px";
        BlurText();
        blur.ValueChanged += (_, _) => { s.BlurRadius = blur.Value; BlurText(); Settings.Save(); };
        root.Controls.Add(blurLabel);
        root.Controls.Add(blur);

        Check("Fareyle üzerine gelince o öğeyi göster", s.RevealOnHover, v => s.RevealOnHover = v);
        Check("Gecikmeden göster", s.NoDelay, v => s.NoDelay = v);
        Check("Fare pencere üzerindeyken tümünü göster", s.RevealAllOnAppHover, v => s.RevealAllOnAppHover = v);
        Check("Ctrl basılıyken tümünü göster", s.RevealWithCtrl, v => s.RevealWithCtrl = v);
        Note("Bulanıklık sayfanın içinde öğelerin kendisine uygulanır; kaydırırken kaymaz. Kısayol: Ctrl+Alt+Shift+B.");

        Header("Otomatik kilit");
        Check("Başka pencereye geçince kilitle", s.LockOnFocusLoss, v => s.LockOnFocusLoss = v);
        Choice("Bekleme süresi", new (string, int)[] { ("Hemen", 0), ("5 saniye", 5), ("10 saniye", 10), ("30 saniye", 30), ("1 dakika", 60), ("5 dakika", 300) },
            s.FocusLossDelay, v => s.FocusLossDelay = v);
        Choice("Hareketsizlikte kilitle", new (string, int)[] { ("Kapalı", 0), ("1 dakika", 1), ("2 dakika", 2), ("5 dakika", 5), ("10 dakika", 10), ("30 dakika", 30) },
            s.IdleMinutes, v => s.IdleMinutes = v);
        Check("Uyku ve Windows kilidinde kilitle", s.LockOnSleep, v => s.LockOnSleep = v);

        Header("Kimlik doğrulama");
        Check("Windows Hello ile açmaya izin ver", s.UseHello, v => s.UseHello = v);
        Check("Pencere öne gelince Windows Hello'yu otomatik sor", s.AutoHello, v => s.AutoHello = v);
        var change = new Button { Text = "Şifreyi değiştir…", AutoSize = true, Margin = new Padding(3, 6, 3, 3) };
        change.Click += (_, _) => AppController.Shared.ShowPasswordForm(PasswordForm.Mode.Change);
        root.Controls.Add(change);

        Header("Genel");
        Check("Windows açılışında başlat (tepside)", s.StartWithWindows, v => s.StartWithWindows = v);
        Check("Açılışta WhatsApp Web penceresini göster", s.OpenWindowOnStart, v => s.OpenWindowOnStart = v);
        Note("Hemen kilitle: Ctrl+Alt+Shift+L. İlk açılışta telefondaki WhatsApp → Bağlı cihazlar → Cihaz bağla ile QR kodu okut.\n" +
             "Pencere arka plandayken WhatsApp seni aktif saymaz; bildirimler telefona düşer.");
    }

    private void Header(string text) => root.Controls.Add(new Label
    {
        Text = text,
        Font = new Font("Segoe UI Semibold", 11.5f),
        AutoSize = true,
        Margin = new Padding(0, root.Controls.Count == 0 ? 0 : 16, 0, 4),
    });

    private void Note(string text) => root.Controls.Add(new Label
    {
        Text = text,
        ForeColor = Color.DimGray,
        AutoSize = true,
        MaximumSize = new Size(460, 0),
        Margin = new Padding(3, 6, 3, 0),
    });

    private CheckBox Check(string text, bool value, Action<bool> set, bool indent = false)
    {
        var c = new CheckBox { Text = text, Checked = value, AutoSize = true, Margin = new Padding(indent ? 22 : 3, 3, 3, 3) };
        c.CheckedChanged += (_, _) => { set(c.Checked); Settings.Save(); };
        root.Controls.Add(c);
        return c;
    }

    private void Choice(string label, (string Text, int Value)[] options, int current, Action<int> set)
    {
        var row = new FlowLayoutPanel { AutoSize = true, FlowDirection = FlowDirection.LeftToRight, Margin = new Padding(0) };
        row.Controls.Add(new Label { Text = label, AutoSize = true, Margin = new Padding(3, 7, 8, 3) });
        var box = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 140 };
        foreach (var o in options) box.Items.Add(o.Text);
        var idx = Array.FindIndex(options, o => o.Value == current);
        box.SelectedIndex = idx >= 0 ? idx : 0;
        box.SelectedIndexChanged += (_, _) => { set(options[box.SelectedIndex].Value); Settings.Save(); };
        row.Controls.Add(box);
        root.Controls.Add(row);
    }
}
