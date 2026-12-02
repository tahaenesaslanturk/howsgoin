using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace HowsGoin;

/// <summary>
/// Şifre asla düz metin saklanmaz: PBKDF2-HMAC-SHA256 (310.000 tur, 16 bayt rastgele tuz) özeti,
/// Windows DPAPI ile (yalnızca bu kullanıcı) şifrelenip %APPDATA%\HowsGoin\password.dat içinde tutulur.
/// </summary>
public static class PasswordStore
{
    private const int Iterations = 310_000;
    private static readonly byte[] Entropy = Encoding.UTF8.GetBytes("HowsGoin.v1");
    private static string FilePath => Path.Combine(Settings.Folder, "password.dat");

    private sealed record Record(int V, string Salt, int Iter, string Hash);

    public static bool HasPassword => Load() != null;

    public static void Set(string password)
    {
        var salt = RandomNumberGenerator.GetBytes(16);
        var hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, Iterations, HashAlgorithmName.SHA256, 32);
        var json = JsonSerializer.SerializeToUtf8Bytes(new Record(1, Convert.ToBase64String(salt), Iterations, Convert.ToBase64String(hash)));
        var protectedBytes = ProtectedData.Protect(json, Entropy, DataProtectionScope.CurrentUser);
        Directory.CreateDirectory(Settings.Folder);
        var tmp = FilePath + ".tmp";
        File.WriteAllBytes(tmp, protectedBytes);
        File.Move(tmp, FilePath, overwrite: true);
    }

    public static bool Verify(string password)
    {
        var rec = Load();
        if (rec == null) return false;
        var salt = Convert.FromBase64String(rec.Salt);
        var expected = Convert.FromBase64String(rec.Hash);
        var actual = Rfc2898DeriveBytes.Pbkdf2(password, salt, rec.Iter, HashAlgorithmName.SHA256, expected.Length);
        return CryptographicOperations.FixedTimeEquals(actual, expected);
    }

    private static Record? Load()
    {
        try
        {
            if (!File.Exists(FilePath)) return null;
            var json = ProtectedData.Unprotect(File.ReadAllBytes(FilePath), Entropy, DataProtectionScope.CurrentUser);
            return JsonSerializer.Deserialize<Record>(json);
        }
        catch { return null; }
    }
}
