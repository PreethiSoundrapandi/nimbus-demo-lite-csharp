using Google.Apis.Auth.OAuth2;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;

namespace Nimbus.Shared;

/// <summary>Small ADC-authenticated REST adapter for Google APIs. Uses the Cloud Run service identity in GCP and ADC locally.</summary>
public sealed class GcpRest
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(20) };
    private GoogleCredential? _credential;
    public GcpRest() { }
    private GoogleCredential Credential => _credential ??= GoogleCredential.GetApplicationDefault().CreateScoped("https://www.googleapis.com/auth/cloud-platform");

    public async Task<JsonDocument> SendAsync(HttpMethod method, string url, object? body = null, CancellationToken ct = default)
    {
        var token = await ((ITokenAccess)Credential).GetAccessTokenForRequestAsync(url, ct);
        using var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (body is not null) request.Content = JsonContent.Create(body);
        using var response = await Http.SendAsync(request, ct);
        var text = await response.Content.ReadAsStringAsync(ct);
        if (!response.IsSuccessStatusCode) throw new HttpRequestException($"Google API returned {(int)response.StatusCode}: {text}");
        return JsonDocument.Parse(string.IsNullOrWhiteSpace(text) ? "{}" : text);
    }

    public async Task<string> ReadSecretAsync(string project, string secret, CancellationToken ct = default)
    {
        var url = $"https://secretmanager.googleapis.com/v1/projects/{Uri.EscapeDataString(project)}/secrets/{Uri.EscapeDataString(secret)}/versions/latest:access";
        using var doc = await SendAsync(HttpMethod.Get, url, ct: ct);
        return System.Text.Encoding.UTF8.GetString(Convert.FromBase64String(doc.RootElement.GetProperty("payload").GetProperty("data").GetString()!));
    }

    public async Task<string> SignDigestAsync(string keyVersion, byte[] sha256Digest, CancellationToken ct = default)
    {
        var url = $"https://cloudkms.googleapis.com/v1/{keyVersion}:asymmetricSign";
        using var doc = await SendAsync(HttpMethod.Post, url, new { digest = new { sha256 = Convert.ToBase64String(sha256Digest) } }, ct);
        return doc.RootElement.GetProperty("signature").GetString()!;
    }

    public async Task<string> SignMlDsa65Async(string keyVersion, byte[] message, CancellationToken ct = default)
    {
        // Pure ML-DSA takes the message bytes, not a pre-hashed SHA-256 digest.
        var url = $"https://cloudkms.googleapis.com/v1/{keyVersion}:asymmetricSign";
        using var doc = await SendAsync(HttpMethod.Post, url, new { data = Convert.ToBase64String(message) }, ct);
        return doc.RootElement.GetProperty("signature").GetString()!;
    }
}

public static class CryptoUtil
{
    public static string Hex(byte[] bytes) => Convert.ToHexString(bytes).ToLowerInvariant();
    public static byte[] Hmac(byte[] key, byte[] message) => System.Security.Cryptography.HMACSHA256.HashData(key, message);
    public static bool FixedHexEquals(string expectedHex, string suppliedHex)
    {
        try { return System.Security.Cryptography.CryptographicOperations.FixedTimeEquals(Convert.FromHexString(expectedHex), Convert.FromHexString(suppliedHex)); }
        catch (FormatException) { return false; }
    }
}
