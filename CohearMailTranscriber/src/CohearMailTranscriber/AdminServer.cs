using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

static class AdminServer
{
    public static async Task RunAsync(string[] args)
    {
        var port = 5080;
        for (var i = 0; i < args.Length - 1; i++)
        {
            if (args[i] == "--admin-port" && int.TryParse(args[i + 1], out var value))
                port = value;
        }

        var listener = new HttpListener();
        listener.Prefixes.Add($"http://127.0.0.1:{port}/");
        listener.Start();
        Console.WriteLine($"Cohear Administration: http://127.0.0.1:{port}/");

        using var shutdown = new CancellationTokenSource();
        Console.CancelKeyPress += (_, e) => { e.Cancel = true; shutdown.Cancel(); };
        var tasks = new List<Task>();
        while (!shutdown.IsCancellationRequested)
        {
            HttpListenerContext context;
            try { context = await listener.GetContextAsync().WaitAsync(shutdown.Token); }
            catch (OperationCanceledException) { break; }
            catch (ObjectDisposedException) { break; }
            tasks.Add(HandleAsync(context));
        }
        listener.Close();
    }

    private static async Task HandleAsync(HttpListenerContext context)
    {
        try
        {
            var request = context.Request;
            var response = context.Response;
            response.Headers["Cache-Control"] = "no-store";

            if (request.HttpMethod == "GET" && request.Url?.AbsolutePath == "/api/config")
            {
                await JsonAsync(response, GetConfig());
            }
            else if (request.HttpMethod == "POST" && request.Url?.AbsolutePath == "/api/save")
            {
                using var body = new StreamReader(request.InputStream);
                using var json = JsonDocument.Parse(await body.ReadToEndAsync());
                SaveConfig(json.RootElement);
                await JsonAsync(response, new { ok = true });
            }
            else if (request.HttpMethod == "POST" && request.Url?.AbsolutePath == "/api/rotate-key")
            {
                using var body = new StreamReader(request.InputStream);
                using var json = JsonDocument.Parse(await body.ReadToEndAsync());
                var mailPassword = json.RootElement.TryGetProperty("mailPassword", out var value)
                    ? value.GetString() : null;
                RotateKey(mailPassword);
                await JsonAsync(response, new { ok = true });
            }
            else if (request.HttpMethod == "GET" && request.Url?.AbsolutePath == "/")
            {
                var bytes = Encoding.UTF8.GetBytes(Html);
                response.ContentType = "text/html; charset=utf-8";
                response.ContentLength64 = bytes.Length;
                await response.OutputStream.WriteAsync(bytes);
            }
            else
            {
                response.StatusCode = 404;
            }
        }
        catch (Exception ex)
        {
            context.Response.StatusCode = 500;
            await JsonAsync(context.Response, new { error = ex.Message });
        }
        finally
        {
            context.Response.Close();
        }
    }

    private static async Task JsonAsync(HttpListenerResponse response, object value)
    {
        response.ContentType = "application/json; charset=utf-8";
        var bytes = Encoding.UTF8.GetBytes(JsonSerializer.Serialize(value));
        response.ContentLength64 = bytes.Length;
        await response.OutputStream.WriteAsync(bytes);
    }

    private static string MainEnvPath()
    {
        var configured = Environment.GetEnvironmentVariable("COHEAR_MAIN_ENV_FILE");
        if (!string.IsNullOrWhiteSpace(configured)) return configured;
        var security = SecurityEnvPath();
        var directory = Path.GetDirectoryName(security);
        if (!string.IsNullOrWhiteSpace(directory))
        {
            var candidates = new[]
            {
                Path.Combine(directory, "CohearMailTranscriber.env"),
                Path.Combine(directory, "CohearMailTranscriber.docker.env"),
                Path.Combine(directory, ".env"),
                Path.Combine(directory, ".env.windows")
            };
            var found = candidates.FirstOrDefault(File.Exists);
            if (found is not null) return found;
        }
        throw new InvalidOperationException("Die Haupt-ENV-Datei konnte nicht gefunden werden. Setzen Sie COHEAR_MAIN_ENV_FILE.");
    }

    private static string SecurityEnvPath()
    {
        var path = Environment.GetEnvironmentVariable("COHEAR_SECURITY_ENV_FILE");
        if (string.IsNullOrWhiteSpace(path))
            throw new InvalidOperationException("COHEAR_SECURITY_ENV_FILE ist nicht gesetzt.");
        return path;
    }

    private static string KeyPath()
    {
        var path = Environment.GetEnvironmentVariable("COHEAR_SECURITY_PRIVATE_KEY_PATH");
        if (string.IsNullOrWhiteSpace(path))
            throw new InvalidOperationException("COHEAR_SECURITY_PRIVATE_KEY_PATH ist nicht gesetzt.");
        return path;
    }

    private static Dictionary<string, string> ReadEnv(string path)
    {
        var values = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        if (!File.Exists(path)) return values;
        foreach (var raw in File.ReadAllLines(path))
        {
            var line = raw.Trim();
            if (line.Length == 0 || line.StartsWith('#')) continue;
            var index = line.IndexOf('=');
            if (index < 1) continue;
            values[line[..index].Trim()] = line[(index + 1)..].Trim();
        }
        return values;
    }

    private static void WriteEnv(string path, Dictionary<string, string> values)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path) ?? ".");
        var lines = values.Select(x => $"{x.Key}={x.Value}");
        File.WriteAllLines(path, lines, new UTF8Encoding(false));
        try { File.SetAttributes(path, FileAttributes.Normal); } catch { }
    }

    private static object GetConfig()
    {
        var main = ReadEnv(MainEnvPath());
        var security = ReadEnv(SecurityEnvPath());
        var plainSecurity = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        if (File.Exists(KeyPath()))
        {
            using var rsa = LoadKey();
            foreach (var pair in security)
                plainSecurity[pair.Key] = DecryptIfNeeded(rsa, pair.Value);
        }
        else
        {
            foreach (var pair in security)
                plainSecurity[pair.Key] = pair.Value;
        }

        var keyPath = KeyPath();
        var keyExists = File.Exists(keyPath);
        return new
        {
            main,
            security = plainSecurity,
            key = new
            {
                path = keyPath,
                exists = keyExists,
                mainEnv = MainEnvPath(),
                securityEnv = SecurityEnvPath()
            }
        };
    }

    private static void SaveConfig(JsonElement root)
    {
        if (root.TryGetProperty("main", out var mainJson))
        {
            var main = mainJson.EnumerateObject()
                .ToDictionary(x => x.Name, x => x.Value.GetString() ?? "", StringComparer.OrdinalIgnoreCase);
            WriteEnv(MainEnvPath(), main);
        }
        if (root.TryGetProperty("security", out var securityJson))
        {
            using var rsa = LoadOrCreateKey();
            var security = securityJson.EnumerateObject().ToDictionary(
                x => x.Name,
                x => IsPasswordName(x.Name)
                    ? Encrypt(rsa, x.Value.GetString() ?? "")
                    : x.Value.GetString() ?? "",
                StringComparer.OrdinalIgnoreCase);
            WriteEnv(SecurityEnvPath(), security);
        }
    }

    private static void RotateKey(string? mailPassword)
    {
        var keyPath = KeyPath();
        if (string.IsNullOrWhiteSpace(mailPassword))
        {
            if (File.Exists(keyPath))
            {
                using var oldKey = LoadKey();
                var existingSecurity = ReadEnv(SecurityEnvPath());
                foreach (var name in new[] { "MAIL_PASSWORD", "IMAP_PASSWORD", "SMTP_PASSWORD" })
                    if (existingSecurity.TryGetValue(name, out var encrypted))
                    {
                        mailPassword = DecryptIfNeeded(oldKey, encrypted);
                        break;
                    }
            }
        }

        using var rsa = RSA.Create(4096);
        Directory.CreateDirectory(Path.GetDirectoryName(keyPath) ?? ".");
        File.WriteAllText(keyPath, rsa.ExportPkcs8PrivateKeyPem(), new UTF8Encoding(false));
        File.WriteAllText(keyPath + ".public.pem", rsa.ExportSubjectPublicKeyInfoPem(), new UTF8Encoding(false));
        var security = ReadEnv(SecurityEnvPath());
        foreach (var name in new[] { "MAIL_PASSWORD", "IMAP_PASSWORD", "SMTP_PASSWORD" })
            if (!string.IsNullOrEmpty(mailPassword) && security.ContainsKey(name))
                security[name] = Encrypt(rsa, mailPassword);
        WriteEnv(SecurityEnvPath(), security);
    }

    private static RSA LoadOrCreateKey()
    {
        var keyPath = KeyPath();
        if (!File.Exists(keyPath))
        {
            var rsa = RSA.Create(4096);
            Directory.CreateDirectory(Path.GetDirectoryName(keyPath) ?? ".");
            File.WriteAllText(keyPath, rsa.ExportPkcs8PrivateKeyPem(), new UTF8Encoding(false));
            return rsa;
        }
        return LoadKey();
    }

    private static RSA LoadKey()
    {
        var rsa = RSA.Create();
        rsa.ImportFromPem(File.ReadAllText(KeyPath()));
        return rsa;
    }

    private static bool IsPasswordName(string name) =>
        name.Contains("PASSWORD", StringComparison.OrdinalIgnoreCase);

    private static string Encrypt(RSA rsa, string plain) =>
        plain.Length == 0 ? "" : "RSA4096:" + Convert.ToBase64String(
            rsa.Encrypt(Encoding.UTF8.GetBytes(plain), RSAEncryptionPadding.OaepSHA256));

    private static string DecryptIfNeeded(RSA rsa, string value)
    {
        const string prefix = "RSA4096:";
        if (!value.StartsWith(prefix, StringComparison.Ordinal)) return value;
        var cipher = Convert.FromBase64String(value[prefix.Length..]);
        return Encoding.UTF8.GetString(rsa.Decrypt(cipher, RSAEncryptionPadding.OaepSHA256));
    }

    private const string Html = """
<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Cohear Mail Transcriber - Administration</title>
<style>
body{font-family:system-ui,sans-serif;max-width:1100px;margin:24px auto;padding:0 16px;color:#17202a}
h1,h2{margin-bottom:12px} section{border:1px solid #ccd3da;border-radius:8px;padding:16px;margin:16px 0}
table{width:100%;border-collapse:collapse} th{text-align:left;width:310px} td,th{padding:7px 4px;border-bottom:1px solid #edf0f2}
input,select{width:100%;box-sizing:border-box;padding:8px;border:1px solid #adb5bd;border-radius:5px}
button{padding:9px 14px;border:0;border-radius:5px;background:#1769aa;color:white;cursor:pointer;margin-right:8px}
.secondary{background:#5c6670}.status{margin-left:12px}.danger{background:#a33}
.path{color:#667;font-size:13px}
</style>
</head>
<body>
<h1>Cohear Mail Transcriber</h1>
<div class="path" id="paths"></div>
<section><h2>Installation</h2><table id="main"></table></section>
<section><h2>Sicherheitswerte</h2><table id="security"></table></section>
<section><h2>RSA-Schlüssel</h2>
<button id="rotate" class="danger">Neuen Schlüssel erzeugen</button>
<span class="status" id="keyStatus"></span>
</section>
<button id="save">Alle Einstellungen speichern</button><span class="status" id="status"></span>
<script>
let config;
const mainTable=document.querySelector('#main');
const securityTable=document.querySelector('#security');
async function load(){
  const r=await fetch('/api/config'); if(!r.ok) throw new Error(await r.text());
  config=await r.json();
  document.querySelector('#paths').textContent=`Main: ${config.key.mainEnv} | Security: ${config.key.securityEnv} | Key: ${config.key.path}`;
  render(mainTable,config.main,false); render(securityTable,config.security,true);
  document.querySelector('#keyStatus').textContent=config.key.exists?'RSA-Key vorhanden':'RSA-Key fehlt';
}
function render(table,values,passwords){
  table.innerHTML='<tr><th>Parameter</th><th>Wert</th></tr>';
  for(const [key,value] of Object.entries(values)){
    const tr=document.createElement('tr');
    const label=key.toLowerCase().includes('password')?'password':'text';
    tr.innerHTML=`<td><code>${esc(key)}</code></td><td><input data-table="${passwords?'security':'main'}" data-key="${esc(key)}" type="${passwords&&label==='password'?'password':'text'}" value="${esc(value)}"></td>`;
    table.appendChild(tr);
  }
}
function esc(v){const d=document.createElement('div');d.textContent=v??'';return d.innerHTML}
function collect(table){
  const result={};
  table.querySelectorAll('input').forEach(i=>result[i.dataset.key]=i.value);
  return result;
}
document.querySelector('#save').onclick=async()=>{
  const status=document.querySelector('#status'); status.textContent='Speichern...';
  const r=await fetch('/api/save',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({main:collect(mainTable),security:collect(securityTable)})});
  const d=await r.json(); status.textContent=r.ok?'Gespeichert':'Fehler: '+(d.error||r.status);
  if(r.ok) await load();
};
document.querySelector('#rotate').onclick=async()=>{
  if(!confirm('Soll ein neuer RSA-Schlüssel erzeugt und das E-Mail-Passwort neu verschlüsselt werden?')) return;
  const status=document.querySelector('#keyStatus'); status.textContent='Erzeuge neuen Schlüssel...';
  const mailPassword=config?.security?.MAIL_PASSWORD||null;
  const r=await fetch('/api/rotate-key',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({mailPassword})});
  const d=await r.json(); status.textContent=r.ok?'Neuer RSA-Key erzeugt':'Fehler: '+(d.error||r.status);
  if(r.ok) await load();
};
load().catch(e=>document.querySelector('#status').textContent='Fehler: '+e.message);
</script>
</body>
</html>
""";
}
