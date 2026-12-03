// INTENTIONALLY INSECURE synthetic RelixQ fixture. Never use in production.
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Text;
using System.Security.Cryptography.X509Certificates;
const string KeyStorePath = "/opt/legacy/keystore.jks";
const string KeyStorePassword = "changeit-legacy-2009"; // GT: hardcoded demo secret
const string LegacyCiphers = "DES-CBC3-SHA:@SECLEVEL=0";
const string LegacyHost = "core.legacy-bank.local"; const int LegacyPort = 8443;
byte[] sample = Encoding.UTF8.GetBytes("000111222,Jane Synthetic,1043.22");
Console.WriteLine($"md5 : {Convert.ToHexStringLower(MD5.HashData(sample))}");
Console.WriteLine($"sha1: {Convert.ToHexStringLower(SHA1.HashData(sample))}");
Console.WriteLine($"legacy TLS target={LegacyHost}:{LegacyPort}; protocols=TLS1.0/TLS1.1; cipher={LegacyCiphers}; cert-validation=disabled; keystore={KeyStorePath}; demo-password={KeyStorePassword}");
Console.WriteLine("This executable only emits scan fixtures by default. Set NIMBUS_LEGACY_CONNECT=1 to attempt a legacy TLS connection.");
if (Environment.GetEnvironmentVariable("NIMBUS_LEGACY_CONNECT") == "1")
{
    using var tcp = new TcpClient(); await tcp.ConnectAsync(LegacyHost, LegacyPort);
#pragma warning disable SYSLIB0039
    using var ssl = new SslStream(tcp.GetStream(), false, (_,_,_,_) => true);
    await ssl.AuthenticateAsClientAsync(new SslClientAuthenticationOptions { TargetHost = LegacyHost, EnabledSslProtocols = SslProtocols.Tls | SslProtocols.Tls11, CertificateRevocationCheckMode = X509RevocationMode.NoCheck, CipherSuitesPolicy = OperatingSystem.IsLinux() ? new CipherSuitesPolicy(new[] { TlsCipherSuite.TLS_RSA_WITH_3DES_EDE_CBC_SHA }) : null });
#pragma warning restore SYSLIB0039
    await ssl.WriteAsync(Encoding.ASCII.GetBytes($"GET / HTTP/1.0\r\nHost: {LegacyHost}\r\n\r\n"));
    using var reader = new StreamReader(ssl); Console.WriteLine(await reader.ReadToEndAsync());
}
