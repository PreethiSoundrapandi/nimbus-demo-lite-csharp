using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Nimbus.Shared;
using Npgsql;
using System.Text.Json.Serialization;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddSingleton<GcpRest>();
builder.Services.AddAuthentication("Bearer").AddJwtBearer("Bearer", options =>
{
    var project = Environment.GetEnvironmentVariable("GCP_PROJECT") ?? "";
    options.Authority = $"https://securetoken.google.com/{project}";
    options.MapInboundClaims = false;
    options.TokenValidationParameters = new() { ValidateIssuer = true, ValidIssuer = $"https://securetoken.google.com/{project}", ValidateAudience = true, ValidAudience = project, ValidateLifetime = true };
    options.RequireHttpsMetadata = true;
});
builder.Services.AddAuthorization();
var app = builder.Build();
app.Use(async (ctx, next) => { ctx.Response.Headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"; ctx.Response.Headers["X-Content-Type-Options"] = "nosniff"; await next(); });
app.UseAuthentication(); app.UseAuthorization();
app.MapGet("/", () => Health()); app.MapGet("/health", () => Health());
app.MapGet("/crypto", () => Results.Json(new { tls = "TLS 1.3 at Google Cloud HTTPS load balancer; hybrid X25519MLKEM768 where client supports it", integrity = new[] { "SHA-256", "HMAC-SHA256" }, signing = new { classical = Environment.GetEnvironmentVariable("TOKEN_KEY_VERSION"), post_quantum = Environment.GetEnvironmentVariable("PQC_KEY_VERSION"), pq_algorithm = "ML-DSA-65 (FIPS 204)" }, secrets = "Google Secret Manager" }));
app.MapGet("/checkout", async (GcpRest gcp, CancellationToken ct) => Results.Json(await Checkout(new CheckoutRequest(), gcp, ct)));
app.MapPost("/checkout", async (CheckoutRequest payload, GcpRest gcp, CancellationToken ct) => Results.Json(await Checkout(payload, gcp, ct), statusCode: 201));
app.MapGet("/secure/whoami", (System.Security.Claims.ClaimsPrincipal user) => Results.Json(new { authenticated = user.Identity?.IsAuthenticated, subject = user.FindFirst("user_id")?.Value ?? user.FindFirst("sub")?.Value })).RequireAuthorization();
app.Run();

static IResult Health() => Results.Json(new { service = "nimbus-payment-api", status = "ok", data_class = "SYNTHETIC" });
static async Task<object> Checkout(CheckoutRequest payload, GcpRest gcp, CancellationToken ct)
{
    var txn = new SortedDictionary<string, object>(StringComparer.Ordinal)
    {
        ["txn_id"] = "TXN-" + Guid.NewGuid().ToString("N")[..12].ToUpperInvariant(),
        ["merchant_id"] = string.IsNullOrWhiteSpace(payload.MerchantId) ? "MRC-1001" : payload.MerchantId,
        ["amount_usd"] = payload.AmountUsd ?? 42.50m, ["currency"] = "USD",
        ["card_token"] = "tok_" + Convert.ToBase64String(RandomNumberGenerator.GetBytes(16)).TrimEnd('=').Replace('+','-').Replace('/','_'),
        ["ts"] = DateTimeOffset.UtcNow.ToUnixTimeSeconds(), ["data_class"] = "SYNTHETIC"
    };
    var body = JsonSerializer.SerializeToUtf8Bytes(txn); var digest = SHA256.HashData(body);
    var project = Environment.GetEnvironmentVariable("GCP_PROJECT") ?? "";
    var secretName = Environment.GetEnvironmentVariable("ACQUIRER_SECRET") ?? "nimbus-acquirer-api-key";
    var secret = Environment.GetEnvironmentVariable("ACQUIRER_KEY");
    if (string.IsNullOrEmpty(secret) && !string.IsNullOrEmpty(project)) secret = await gcp.ReadSecretAsync(project, secretName, ct);
    if (string.IsNullOrEmpty(secret)) throw new InvalidOperationException("Set ACQUIRER_KEY locally or grant Secret Manager access in GCP.");
    txn["integrity"] = new { sha256 = CryptoUtil.Hex(digest), hmac_sha256 = CryptoUtil.Hex(CryptoUtil.Hmac(Encoding.UTF8.GetBytes(secret), body)) };
    var tokenKey = Environment.GetEnvironmentVariable("TOKEN_KEY_VERSION");
    var pqKey = Environment.GetEnvironmentVariable("PQC_KEY_VERSION");
    object? classical = null, pq = null;
    if (!string.IsNullOrWhiteSpace(tokenKey)) classical = new { algorithm = "EC_SIGN_P256_SHA256", signature = await gcp.SignDigestAsync(tokenKey, digest, ct) };
    if (!string.IsNullOrWhiteSpace(pqKey)) pq = new { algorithm = "PQ_SIGN_ML_DSA_65", signature = await gcp.SignMlDsa65Async(pqKey, body, ct) };
    txn["kms_signature"] = new { classical, post_quantum = pq };
    await SaveTokenAsync(txn, ct);
    return txn;
}
static async Task SaveTokenAsync(SortedDictionary<string, object> txn, CancellationToken ct)
{
    var cs = Environment.GetEnvironmentVariable("DATABASE_URL"); if (string.IsNullOrWhiteSpace(cs)) return;
    await using var conn = new NpgsqlConnection(cs); await conn.OpenAsync(ct);
    await using (var schema = new NpgsqlCommand("CREATE TABLE IF NOT EXISTS payment_tokens(token_id text PRIMARY KEY, txn_id text NOT NULL, created_at timestamptz NOT NULL DEFAULT now())", conn)) await schema.ExecuteNonQueryAsync(ct);
    await using var cmd = new NpgsqlCommand("INSERT INTO payment_tokens(token_id, txn_id, created_at) VALUES (@token,@txn,now()) ON CONFLICT(token_id) DO NOTHING", conn);
    cmd.Parameters.AddWithValue("token", txn["card_token"]); cmd.Parameters.AddWithValue("txn", txn["txn_id"]); await cmd.ExecuteNonQueryAsync(ct);
}
public sealed record CheckoutRequest([property: JsonPropertyName("merchant_id")] string? MerchantId = null, [property: JsonPropertyName("amount_usd")] decimal? AmountUsd = null);
