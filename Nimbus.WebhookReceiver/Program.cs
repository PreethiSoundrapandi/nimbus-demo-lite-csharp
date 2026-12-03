using Nimbus.Shared;
using System.Text;
using Npgsql;
var builder = WebApplication.CreateBuilder(args); builder.Services.AddSingleton<GcpRest>();
var app = builder.Build();
app.MapGet("/health", () => Results.Json(new { service = "nimbus-webhook-receiver", status = "ok" }));
app.MapPost("/webhooks/partner", async (HttpRequest request, GcpRest gcp, CancellationToken ct) =>
{
    using var ms = new MemoryStream(); await request.Body.CopyToAsync(ms, ct); var body = ms.ToArray();
    var secret = Environment.GetEnvironmentVariable("WEBHOOK_SECRET");
    if (string.IsNullOrEmpty(secret)) { var project = Environment.GetEnvironmentVariable("GCP_PROJECT") ?? ""; var name = Environment.GetEnvironmentVariable("WEBHOOK_SECRET_NAME") ?? "nimbus-webhook-hmac"; if (string.IsNullOrEmpty(project)) return Results.Problem("Webhook secret is not configured", statusCode: 500); secret = await gcp.ReadSecretAsync(project, name, ct); }
    var expected = CryptoUtil.Hex(CryptoUtil.Hmac(Encoding.UTF8.GetBytes(secret), body)); var supplied = request.Headers["X-Nimbus-Signature"].ToString();
    if (!CryptoUtil.FixedHexEquals(expected, supplied)) return Results.Json(new { error = "invalid signature", algorithm = "HMAC-SHA256" }, statusCode: 401);
    var eventId = "EVT-" + Guid.NewGuid().ToString("N")[..12].ToUpperInvariant();
    await SaveEventAsync(eventId, ct);
    return Results.Json(new { accepted = eventId, algorithm = "HMAC-SHA256", data_class = "SYNTHETIC" }, statusCode: 202);
}); app.Run();

static async Task SaveEventAsync(string eventId, CancellationToken ct)
{
    var cs = Environment.GetEnvironmentVariable("DATABASE_URL");
    if (string.IsNullOrWhiteSpace(cs)) return;
    await using var conn = new NpgsqlConnection(cs);
    await conn.OpenAsync(ct);
    await using (var schema = new NpgsqlCommand("CREATE TABLE IF NOT EXISTS webhook_events(event_id text PRIMARY KEY, received_at timestamptz NOT NULL DEFAULT now())", conn)) await schema.ExecuteNonQueryAsync(ct);
    await using var cmd = new NpgsqlCommand("INSERT INTO webhook_events(event_id, received_at) VALUES (@id, now()) ON CONFLICT(event_id) DO NOTHING", conn);
    cmd.Parameters.AddWithValue("id", eventId);
    await cmd.ExecuteNonQueryAsync(ct);
}
