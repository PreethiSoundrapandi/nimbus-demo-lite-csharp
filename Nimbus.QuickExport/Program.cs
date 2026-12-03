var app = WebApplication.CreateBuilder(args).Build();
app.MapGet("/", () => Results.Json(new { data_class = "SYNTHETIC", auth = "NONE (intentional demo finding)", merchants = new[] { new { merchant_id = "MRC-1001", name = "Synthetic Coffee Co", mcc = "5814", settlement_acct = "XXXX-1111" }, new { merchant_id = "MRC-1002", name = "Demo Books Ltd", mcc = "5942", settlement_acct = "XXXX-2222" }, new { merchant_id = "MRC-1003", name = "Fake Fuel Stop", mcc = "5541", settlement_acct = "XXXX-3333" } } }));
app.MapGet("/health", () => Results.Ok(new { status = "ok" })); app.Run();
