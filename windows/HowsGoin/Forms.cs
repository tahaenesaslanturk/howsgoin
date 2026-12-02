using System.Text.Json;

namespace HowsGoin;

/// <summary>Gömülü kaynaklar: simge, logo, ortak sayfa betiği.</summary>
internal static class Assets
{
    private static Stream Res(string name) =>
        typeof(Assets).Assembly.GetManifestResourceStream(name) ?? throw new InvalidOperationException(name);

    public static Icon Icon { get; } = new(Res("HowsGoin.ico"));
    public static Image Logo { get; } = Image.FromStream(Res("logo.png"));
    public static string Text(string name) { using var r = new StreamReader(Res(name)); return r.ReadToEnd(); }
}

/// <summary>shared/web/bootstrap.js şablonunu doldurur (Mac sürümüyle aynı betik).</summary>
internal static class WebAssets
{
    private static readonly string Template = Assets.Text("bootstrap.js");
    private static readonly string Selectors = Assets.Text("selectors.json");

    public static string Bootstrap(string attributes, int blur, bool active) => Template
        .Replace("__WL_SELECTORS__", Selectors)
        .Replace("__WL_ATTRS__", JsonSerializer.Serialize(attributes))
        .Replace("__WL_BLUR__", blur.ToString(System.Globalization.CultureInfo.InvariantCulture))
        .Replace("__WL_ACTIVE__", active ? "true" : "false");
}

/// <summary>Tek alanlı şifre sorusu.</summary>
public sealed class PromptForm : Form
{
    private readonly TextBox box = new() { UseSystemPasswordChar = true, Width = 300 };

    private PromptForm(string title, string message, string placeholder)
    {
        Text = title;
        Icon = Assets.Icon;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        TopMost = true;
        Font = new Font("Segoe UI", 10f);
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;
        Padding = new Padding(18);

        var layout = new TableLayoutPanel { ColumnCount = 1, AutoSize = true, Dock = DockStyle.Fill };
        layout.Controls.Add(new Label { Text = message, AutoSize = true, MaximumSize = new Size(320, 0), Margin = new Padding(0, 0, 0, 10) });
        box.PlaceholderText = placeholder;
        layout.Controls.Add(box);
        var buttons = new FlowLayoutPanel { FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Dock = DockStyle.Fill, Margin = new Padding(0, 14, 0, 0) };
        var ok = new Button { Text = "Tamam", DialogResult = DialogResult.OK, AutoSize = true };
        var cancel = new Button { Text = "Vazgeç", DialogResult = DialogResult.Cancel, AutoSize = true };
        buttons.Controls.Add(ok);
        buttons.Controls.Add(cancel);
        layout.Controls.Add(buttons);
        Controls.Add(layout);
        AcceptButton = ok;
        CancelButton = cancel;
    }

    public static string? Ask(IWin32Window? owner, string title, string message, string placeholder)
    {
        using var f = new PromptForm(title, message, placeholder);
        return (owner == null ? f.ShowDialog() : f.ShowDialog(owner)) == DialogResult.OK ? f.box.Text : null;
    }
}

/// <summary>Şifre belirleme / değiştirme / sıfırlama.</summary>
public sealed class PasswordForm : Form
{
    public enum Mode { Create, Change, Reset }

    private readonly Mode mode;
    private readonly TextBox current = new() { UseSystemPasswordChar = true, PlaceholderText = "Mevcut şifre" };
    private readonly TextBox newPassword = new() { UseSystemPasswordChar = true, PlaceholderText = "Yeni şifre (en az 4 karakter)" };
    private readonly TextBox confirm = new() { UseSystemPasswordChar = true, PlaceholderText = "Yeni şifre (tekrar)" };
    private readonly Label error = new() { ForeColor = Color.Firebrick, AutoSize = true, MaximumSize = new Size(360, 0) };

    public PasswordForm(Mode mode)
    {
        this.mode = mode;
        Text = "HowsGoin";
        Icon = Assets.Icon;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        TopMost = true;
        Font = new Font("Segoe UI", 10f);
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;
        Padding = new Padding(22);

        var layout = new TableLayoutPanel { ColumnCount = 1, AutoSize = true, Dock = DockStyle.Fill };
        layout.Controls.Add(new Label
        {
            Text = mode switch { Mode.Create => "HowsGoin şifresi belirle", Mode.Change => "Şifreyi değiştir", _ => "Yeni şifre belirle" },
            Font = new Font("Segoe UI Semibold", 14f),
            AutoSize = true,
        });
        layout.Controls.Add(new Label
        {
            Text = mode switch
            {
                Mode.Create => "WhatsApp kilidini açmak için kullanılacak. Kaydederken Windows Hello ya da Windows şifrenle onay istenir.",
                Mode.Change => "Önce mevcut HowsGoin şifreni gir.",
                _ => "Kimliğin doğrulandı. Yeni bir HowsGoin şifresi belirle.",
            },
            ForeColor = Color.DimGray,
            AutoSize = true,
            MaximumSize = new Size(360, 0),
            Margin = new Padding(0, 4, 0, 12),
        });
        foreach (var tb in mode == Mode.Change ? new[] { current, newPassword, confirm } : new[] { newPassword, confirm })
        {
            tb.Width = 360;
            tb.Margin = new Padding(0, 0, 0, 8);
            layout.Controls.Add(tb);
        }
        layout.Controls.Add(error);

        var buttons = new FlowLayoutPanel { FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Dock = DockStyle.Fill, Margin = new Padding(0, 10, 0, 0) };
        var save = new Button { Text = "Kaydet", AutoSize = true };
        save.Click += async (_, _) => await SaveAsync();
        var cancel = new Button { Text = "Vazgeç", AutoSize = true, DialogResult = DialogResult.Cancel };
        cancel.Click += (_, _) => Close();
        buttons.Controls.Add(save);
        buttons.Controls.Add(cancel);
        if (mode == Mode.Change)
        {
            var forgot = new LinkLabel { Text = "Şifremi unuttum", AutoSize = true, Margin = new Padding(0, 8, 60, 0) };
            forgot.LinkClicked += async (_, _) =>
            {
                if (await Auth.OwnerAsync(this, "HowsGoin şifresini sıfırlamak için")) Store();
                else error.Text = "Kimlik doğrulaması başarısız.";
            };
            buttons.Controls.Add(forgot);
        }
        layout.Controls.Add(buttons);
        Controls.Add(layout);
        AcceptButton = save;
        CancelButton = cancel;
    }

    private async Task SaveAsync()
    {
        error.Text = "";
        if (newPassword.Text.Length < 4) { error.Text = "Şifre en az 4 karakter olmalı."; return; }
        if (newPassword.Text != confirm.Text) { error.Text = "Şifreler eşleşmiyor."; return; }
        switch (mode)
        {
            case Mode.Change:
                switch (AppController.Shared.CheckPassword(current.Text, out var wait))
                {
                    case UnlockResult.Success or UnlockResult.NoPassword: Store(); break;
                    case UnlockResult.LockedOut: error.Text = $"Çok fazla hatalı deneme. {Math.Ceiling(wait.TotalSeconds)} sn bekle."; break;
                    default: error.Text = "Mevcut şifre hatalı."; break;
                }
                break;
            case Mode.Create:
                if (await Auth.OwnerAsync(this, "HowsGoin şifresini kaydetmek için")) Store();
                else error.Text = "Kimlik doğrulaması başarısız.";
                break;
            case Mode.Reset:
                Store();
                break;
        }
    }

    private void Store()
    {
        try
        {
            PasswordStore.Set(newPassword.Text);
            Close();
        }
        catch (Exception ex) { error.Text = "Şifre kaydedilemedi: " + ex.Message; }
    }
}
