using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using MailKit;
using MailKit.Net.Imap;
using MailKit.Net.Smtp;
using MailKit.Search;
using MailKit.Security;
using MimeKit;

Console.OutputEncoding = Encoding.UTF8;
var runMode = ParseRunMode(args);
if (runMode == "admin")
{
    await AdminServer.RunAsync(args);
    return;
}
LoadSecurityEnvironment();
var cfg = Settings.FromEnvironment(runMode);
Directory.CreateDirectory(cfg.WorkDir);
var logWriter = new DualOutputTextWriter(cfg.WorkDir, Console.Out);
Console.SetOut(logWriter);
var errorLogWriter = new DualOutputTextWriter(cfg.WorkDir, Console.Error, "ERROR");
Console.SetError(errorLogWriter);
var state = await State.LoadAsync(cfg.StateFile);

Console.WriteLine($"Cohear Mail Transcriber gestartet. IMAP={cfg.ImapHost}:{cfg.ImapPort}, Ordner={cfg.ImapFolder}, Modus={cfg.RunMode}, Intervall={cfg.PollSeconds}s");
using var shutdown = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; shutdown.Cancel(); };

if (cfg.RunOnce)
{
    try { await ProcessMailboxAsync(cfg, state, shutdown.Token); }
    catch (OperationCanceledException) when (shutdown.IsCancellationRequested) { }
    catch (Exception ex) { Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] Fehler: {ex}"); }
    return;
}

while (!shutdown.IsCancellationRequested)
{
    if (IsWithinSchedule(cfg, DateTime.Now))
    {
        try { await ProcessMailboxAsync(cfg, state, shutdown.Token); }
        catch (OperationCanceledException) when (shutdown.IsCancellationRequested) { }
        catch (Exception ex) { Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] Fehler: {ex}"); }
    }
    else
    {
        Console.WriteLine($"[{DateTimeOffset.Now:u}] Außerhalb des konfigurierten Abfragefensters.");
    }

    try { await Task.Delay(TimeSpan.FromSeconds(cfg.PollSeconds), shutdown.Token); }
    catch (OperationCanceledException) { }
}

static void LoadSecurityEnvironment()
{
    var securityFile = Environment.GetEnvironmentVariable("COHEAR_SECURITY_ENV_FILE");
    if (string.IsNullOrWhiteSpace(securityFile) || !File.Exists(securityFile)) return;

    foreach (var rawLine in File.ReadAllLines(securityFile))
    {
        var line = rawLine.Trim();
        if (line.Length == 0 || line.StartsWith('#')) continue;
        var separator = line.IndexOf('=');
        if (separator < 1) continue;
        var name = line[..separator].Trim();
        var value = line[(separator + 1)..].Trim();
        if (value.Length >= 2 && ((value[0] == '"' && value[^1] == '"') || (value[0] == '\'' && value[^1] == '\'')))
            value = value[1..^1];
        Environment.SetEnvironmentVariable(name, value);
    }

    var keyPath = Environment.GetEnvironmentVariable("COHEAR_SECURITY_PRIVATE_KEY_PATH");
    if (string.IsNullOrWhiteSpace(keyPath)) return;
    if (!File.Exists(keyPath)) throw new InvalidOperationException($"COHEAR_SECURITY_PRIVATE_KEY_PATH existiert nicht: {keyPath}");

    using var rsa = RSA.Create();
    rsa.ImportFromPem(File.ReadAllText(keyPath));
    foreach (var name in new[] { "MAIL_PASSWORD", "MAIL_USERNAME", "IMAP_PASSWORD", "SMTP_PASSWORD" })
    {
        var encrypted = Environment.GetEnvironmentVariable(name);
        if (string.IsNullOrWhiteSpace(encrypted) || !encrypted.StartsWith("RSA4096:", StringComparison.Ordinal)) continue;
        try
        {
            var cipherText = Convert.FromBase64String(encrypted["RSA4096:".Length..]);
            var plainText = rsa.Decrypt(cipherText, RSAEncryptionPadding.OaepSHA256);
            Environment.SetEnvironmentVariable(name, Encoding.UTF8.GetString(plainText));
        }
        catch (CryptographicException ex)
        {
            throw new InvalidOperationException($"Sicherheitswert {name} konnte nicht mit dem privaten RSA-Key entschlüsselt werden.", ex);
        }
    }
}

static bool IsWithinSchedule(Settings cfg, DateTime now)
{
    var day = now.DayOfWeek;
    var time = now.TimeOfDay;
    var schedule = cfg.ScheduleDays.ToLowerInvariant();

    if (day == DayOfWeek.Saturday)
        return schedule.Contains("sat") && time >= cfg.SaturdayStart && time <= cfg.SaturdayEnd;

    if (day == DayOfWeek.Monday || day == DayOfWeek.Tuesday || day == DayOfWeek.Wednesday ||
        day == DayOfWeek.Thursday || day == DayOfWeek.Friday)
        return (schedule.Contains("mon-fri") || schedule.Contains("weekday") || schedule.Contains("werktag"))
            && time >= cfg.WeekdayStart && time <= cfg.WeekdayEnd;

    return schedule.Contains("sun") && time >= cfg.WeekdayStart && time <= cfg.WeekdayEnd;
}

static async Task ProcessMailboxAsync(Settings cfg, State state, CancellationToken ct)
{
    using var imap = new ImapClient();
    imap.CheckCertificateRevocation = true;
    await imap.ConnectAsync(cfg.ImapHost, cfg.ImapPort, cfg.ImapSecurity, ct);
    await imap.AuthenticateAsync(cfg.Username, cfg.Password, ct);

    var folder = await imap.GetFolderAsync(cfg.ImapFolder, ct);
    await folder.OpenAsync(FolderAccess.ReadWrite, ct);
    var query = cfg.OnlyUnread ? SearchQuery.NotSeen : SearchQuery.All;
    var uids = await folder.SearchAsync(query, ct);

    foreach (var uid in uids.Take(cfg.MaxMessagesPerRun))
    {
        var key = $"{folder.UidValidity}:{uid.Id}";
        if (state.Processed.Contains(key)) continue;

        var message = await folder.GetMessageAsync(uid, ct);
        if (IsLoop(message, cfg))
        {
            await MarkProcessedAsync(folder, uid, key, state, cfg, ct);
            continue;
        }

        var fromSender = message.From.Mailboxes.FirstOrDefault();
        if (cfg.AllowedSenders.Count > 0 &&
            (fromSender is null || !cfg.AllowedSenders.Contains(fromSender.Address)))
        {
            Console.WriteLine($"UID {uid}: Absender nicht in ALLOWED_SENDER_LIST.");
            await MarkProcessedAsync(folder, uid, key, state, cfg, ct);
            continue;
        }
        if (!string.IsNullOrWhiteSpace(cfg.Keyword) &&
            (message.Subject is null || !message.Subject.StartsWith(cfg.Keyword, StringComparison.OrdinalIgnoreCase)))
        {
            Console.WriteLine($"UID {uid}: Betreff beginnt nicht mit KEYWORD.");
            await MarkProcessedAsync(folder, uid, key, state, cfg, ct);
            continue;
        }

        var sender = ResolveReturnRecipient(cfg, message);
        if (sender is null)
        {
            Console.Error.WriteLine($"UID {uid}: kein antwortbarer Absender.");
            await MarkProcessedAsync(folder, uid, key, state, cfg, ct);
            continue;
        }

        var audio = message.Attachments
            .OfType<MimePart>()
            .Where(p => IsAudio(p, cfg.AudioExtensions))
            .ToList();
        if (audio.Count == 0) continue;

        var jobDir = Path.Combine(cfg.WorkDir, $"{DateTime.UtcNow:yyyyMMddHHmmss}-{uid.Id}");
        Directory.CreateDirectory(jobDir);
        var results = new List<TranscriptResult>();
        try
        {
            foreach (var part in audio)
            {
                var name = SafeFileName(part.FileName ?? $"audio-{results.Count + 1}.wav");
                var sourcePath = Path.Combine(jobDir, name);
                var partContent = part.Content ?? throw new InvalidOperationException($"Anhang {name} enthält keinen lesbaren MIME-Inhalt.");
                await using (var output = File.Create(sourcePath)) await partContent.DecodeToAsync(output, ct);
                if (new FileInfo(sourcePath).Length > cfg.MaxAttachmentBytes)
                    throw new InvalidOperationException($"Anhang {name} überschreitet MAX_ATTACHMENT_MIB.");

                var normalizedPath = await NormalizeAudioAsync(cfg, sourcePath, ct);
                results.Add(await TranscribeAsync(cfg, name, normalizedPath, ct));
            }

            var reply = BuildReply(cfg, message, sender, audio, results);
            await SendAsync(cfg, reply, ct);
            if (cfg.OriginalMailAction == OriginalMailAction.Delete)
            {
                await folder.AddFlagsAsync(uid, MessageFlags.Deleted, true, ct);
                await folder.ExpungeAsync(ct);
            }
            else
            {
                await folder.AddFlagsAsync(uid, MessageFlags.Answered | MessageFlags.Seen, true, ct);
            }
            await MarkProcessedAsync(folder, uid, key, state, cfg, ct);
            Console.WriteLine($"UID {uid}: {results.Count} Audiodatei(en) verarbeitet, Antwort an {sender.Address} gesendet.");
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"UID {uid}: Verarbeitung fehlgeschlagen: {ex.Message}");
            if (cfg.SendErrorReply)
            {
                var errorReply = BuildErrorReply(cfg, message, sender, ex.Message);
                await SendAsync(cfg, errorReply, ct);
            }
            if (cfg.MarkSeenOnError) await folder.AddFlagsAsync(uid, MessageFlags.Seen, true, ct);
        }
        finally
        {
            if (!cfg.KeepWorkFiles) try { Directory.Delete(jobDir, true); } catch { }
        }
    }

    await imap.DisconnectAsync(true, ct);
}

static bool IsLoop(MimeMessage m, Settings c) =>
    m.Headers.Contains(c.LoopHeader) ||
    m.From.Mailboxes.Any(x => x.Address.Equals(c.MailFrom, StringComparison.OrdinalIgnoreCase));

static bool IsAudio(MimePart part, HashSet<string> extensions)
{
    var ext = Path.GetExtension(part.FileName ?? "").ToLowerInvariant();
    return extensions.Contains(ext) && (part.ContentType.MediaType.Equals("audio", StringComparison.OrdinalIgnoreCase) || ext == ".wav");
}

static async Task<TranscriptResult> TranscribeAsync(Settings c, string displayFileName, string normalizedAudioPath, CancellationToken ct)
{
    var args = new List<string> { "--model", c.ModelPath };
    if (!string.IsNullOrWhiteSpace(c.Language) && c.Language != "auto") { args.Add("--language"); args.Add(c.Language); }
    if (c.Clean) args.Add("--clean");
    if (c.Int8) args.Add("--int8");
    if (c.Cuda) args.Add("--cuda");
    if (c.Threads > 0) { args.Add("--threads"); args.Add(c.Threads.ToString()); }
    if (c.NoDither) args.Add("--no-dither");
    if (c.Timing) args.Add("--timing");
    args.Add(normalizedAudioPath);

    var (stdout, stderr, exitCode) = await RunProcessAsync(c.CohearBinary, args, c.CohearTimeoutSeconds, "cohear", ct);
    stdout = stdout.Trim();
    stderr = stderr.Trim();
    if (exitCode != 0) throw new InvalidOperationException($"cohear Exit-Code {exitCode}: {stderr}");
    if (string.IsNullOrWhiteSpace(stdout)) throw new InvalidOperationException("cohear lieferte kein Transkript.");
    return new TranscriptResult(displayFileName, stdout, stderr);
}

static async Task<string> NormalizeAudioAsync(Settings c, string inputPath, CancellationToken ct)
{
    var ext = Path.GetExtension(inputPath).ToLowerInvariant();
    if (!c.NormalizeExtensions.Contains(ext)) return inputPath;

    var outputPath = Path.Combine(Path.GetDirectoryName(inputPath) ?? ".", $"{Path.GetFileNameWithoutExtension(inputPath)}.normalized.wav");
    var args = new[]
    {
        "-y",
        "-i", inputPath,
        "-vn",
        "-acodec", "pcm_s16le",
        "-ac", "1",
        "-ar", c.NormalizeSampleRate.ToString(),
        outputPath
    };

    var (_, stderr, exitCode) = await RunProcessAsync(c.FfmpegBinary, args, c.FfmpegTimeoutSeconds, "ffmpeg", ct);
    if (exitCode != 0) throw new InvalidOperationException($"ffmpeg Exit-Code {exitCode}: {stderr.Trim()}");
    return outputPath;
}

static async Task<(string StdOut, string StdErr, int ExitCode)> RunProcessAsync(
    string binary,
    IEnumerable<string> args,
    int timeoutSeconds,
    string processLabel,
    CancellationToken ct)
{
    var psi = new ProcessStartInfo(binary) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
    foreach (var arg in args) psi.ArgumentList.Add(arg);
    using var process = Process.Start(psi) ?? throw new InvalidOperationException($"{processLabel} konnte nicht gestartet werden: {binary}");
    var stdoutTask = process.StandardOutput.ReadToEndAsync(ct);
    var stderrTask = process.StandardError.ReadToEndAsync(ct);
    using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
    timeout.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));
    try { await process.WaitForExitAsync(timeout.Token); }
    catch (OperationCanceledException)
    {
        try { process.Kill(true); } catch { }
        throw new TimeoutException($"{processLabel} Zeitlimit überschritten.");
    }

    return (await stdoutTask, await stderrTask, process.ExitCode);
}

static MimeMessage BuildReply(Settings c, MimeMessage original, MailboxAddress recipient, List<MimePart> parts, List<TranscriptResult> results)
{
    var reply = NewReply(c, original, recipient);
    var text = new StringBuilder();
    text.AppendLine(c.ReplyIntro).AppendLine();
    foreach (var r in results)
    {
        text.AppendLine($"--- {r.FileName} ---").AppendLine(r.Text).AppendLine();
        if (c.IncludeTiming && !string.IsNullOrWhiteSpace(r.Diagnostics)) text.AppendLine(r.Diagnostics).AppendLine();
    }
    text.AppendLine(c.ReplyFooter);
    var builder = new BodyBuilder { TextBody = text.ToString() };
    foreach (var p in parts)
    {
        using var ms = new MemoryStream();
        var partContent = p.Content ?? throw new InvalidOperationException("Anhang enthält keinen lesbaren MIME-Inhalt.");
        partContent.DecodeTo(ms); ms.Position = 0;
        builder.Attachments.Add(SafeFileName(p.FileName ?? "audio.wav"), ms.ToArray(), p.ContentType);
    }
    reply.Body = builder.ToMessageBody();
    return reply;
}

static MimeMessage BuildErrorReply(Settings c, MimeMessage original, MailboxAddress recipient, string error)
{
    var reply = NewReply(c, original, recipient);
    reply.Body = new TextPart("plain") { Text = $"Die Audio-Transkription konnte nicht abgeschlossen werden.\n\nFehler: {error}\n\n{c.ReplyFooter}" };
    return reply;
}

static MailboxAddress? ResolveReturnRecipient(Settings c, MimeMessage original)
{
    return c.ReturnTo switch
    {
        ReturnToMode.From => original.From.Mailboxes.FirstOrDefault(),
        ReturnToMode.ReplyTo => original.ReplyTo.Mailboxes.FirstOrDefault()
            ?? original.From.Mailboxes.FirstOrDefault(),
        ReturnToMode.Address or ReturnToMode.Static => new MailboxAddress(c.ReturnToAddress, c.ReturnToAddress),
        _ => original.ReplyTo.Mailboxes.FirstOrDefault() ?? original.From.Mailboxes.FirstOrDefault()
    };
}

static MimeMessage NewReply(Settings c, MimeMessage original, MailboxAddress recipient)
{
    var reply = new MimeMessage();
    reply.From.Add(new MailboxAddress(c.MailFromName, c.MailFrom));
    reply.To.Add(recipient);
    reply.Subject = original.Subject?.StartsWith("Re:", StringComparison.OrdinalIgnoreCase) == true ? original.Subject : $"Re: {original.Subject}";
    if (!string.IsNullOrWhiteSpace(original.MessageId))
    {
        reply.InReplyTo = original.MessageId;
        foreach (var id in original.References) reply.References.Add(id);
        reply.References.Add(original.MessageId);
    }
    reply.Headers.Add(c.LoopHeader, "true");
    return reply;
}

static async Task SendAsync(Settings c, MimeMessage message, CancellationToken ct)
{
    using var smtp = new SmtpClient();
    smtp.CheckCertificateRevocation = true;
    await smtp.ConnectAsync(c.SmtpHost, c.SmtpPort, c.SmtpSecurity, ct);
    await smtp.AuthenticateAsync(c.Username, c.Password, ct);
    await smtp.SendAsync(message, ct);
    await smtp.DisconnectAsync(true, ct);
}

static async Task MarkProcessedAsync(IMailFolder folder, UniqueId uid, string key, State state, Settings cfg, CancellationToken ct)
{
    state.Processed.Add(key);
    await state.SaveAsync(cfg.StateFile, ct);
}

static string SafeFileName(string name)
{
    name = Path.GetFileName(name);
    foreach (var ch in Path.GetInvalidFileNameChars()) name = name.Replace(ch, '_');
    return string.IsNullOrWhiteSpace(name) ? "audio.wav" : name;
}

static string ParseRunMode(string[] args)
{
    for (var i = 0; i < args.Length; i++)
    {
        if (args[i].Equals("--once", StringComparison.OrdinalIgnoreCase) ||
            args[i].Equals("once", StringComparison.OrdinalIgnoreCase))
            return "once";
        if (args[i].Equals("--daemon", StringComparison.OrdinalIgnoreCase) ||
            args[i].Equals("daemon", StringComparison.OrdinalIgnoreCase))
            return "daemon";
        if (args[i].Equals("--admin", StringComparison.OrdinalIgnoreCase) ||
            args[i].Equals("admin", StringComparison.OrdinalIgnoreCase))
            return "admin";
        if (args[i].Equals("--mode", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
        {
            var value = args[++i];
            if (value.Equals("once", StringComparison.OrdinalIgnoreCase)) return "once";
            if (value.Equals("daemon", StringComparison.OrdinalIgnoreCase)) return "daemon";
            if (value.Equals("admin", StringComparison.OrdinalIgnoreCase)) return "admin";
            throw new ArgumentException("Argument --mode muss daemon, once oder admin sein.");
        }
    }
    return "daemon";
}

sealed record TranscriptResult(string FileName, string Text, string Diagnostics);

sealed class DualOutputTextWriter : TextWriter
{
    private static readonly object LogLock = new();
    private readonly TextWriter _console;
    private readonly string _logPath;
    private readonly string _prefix;

    public DualOutputTextWriter(string workDir, TextWriter console, string prefix = "")
    {
        _console = console;
        _prefix = string.IsNullOrWhiteSpace(prefix) ? "" : $"[{prefix}] ";
        _logPath = Path.Combine(workDir, "cohear-mail.log");
        Directory.CreateDirectory(workDir);
    }

    public override Encoding Encoding => _console.Encoding;

    public override void Write(char value)
    {
        _console.Write(value);
    }

    public override void Write(string? value)
    {
        _console.Write(value);
        if (!string.IsNullOrEmpty(value))
            Append(value);
    }

    public override void WriteLine(string? value)
    {
        _console.WriteLine(value);
        Append(value);
    }

    public override void WriteLine()
    {
        _console.WriteLine();
        Append("");
    }

    public override void Flush()
    {
        _console.Flush();
    }

    private void Append(string? value)
    {
        lock (LogLock)
        {
            var timestamp = DateTimeOffset.Now.ToString("O");
            File.AppendAllText(_logPath, $"[{timestamp}] {_prefix}{value}{Environment.NewLine}", Encoding.UTF8);
        }
    }
}

enum OriginalMailAction
{
    Read,
    Delete
}

enum ReturnToMode
{
    From,
    ReplyTo,
    Address,
    Static
}

sealed class State
{
    public HashSet<string> Processed { get; set; } = new(StringComparer.Ordinal);
    public static async Task<State> LoadAsync(string path) => File.Exists(path)
        ? JsonSerializer.Deserialize<State>(await File.ReadAllTextAsync(path)) ?? new State()
        : new State();
    public async Task SaveAsync(string path, CancellationToken ct)
    {
        var tmp = path + ".tmp";
        await File.WriteAllTextAsync(tmp, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }), ct);
        File.Move(tmp, path, true);
    }
}

sealed record Settings(
    string ImapHost, int ImapPort, SecureSocketOptions ImapSecurity, string ImapFolder,
    string SmtpHost, int SmtpPort, SecureSocketOptions SmtpSecurity,
    string Username, string Password, string MailFrom, string MailFromName,
    HashSet<string> AllowedSenders, string Keyword, ReturnToMode ReturnTo, string ReturnToAddress,
    string CohearBinary, string ModelPath, string Language, bool Clean, bool Int8, bool Cuda,
    int Threads, bool NoDither, bool Timing, int CohearTimeoutSeconds,
    string FfmpegBinary, int FfmpegTimeoutSeconds, int NormalizeSampleRate, HashSet<string> NormalizeExtensions,
    int PollSeconds, bool OnlyUnread, int MaxMessagesPerRun, long MaxAttachmentBytes,
    HashSet<string> AudioExtensions, string WorkDir, string StateFile, bool KeepWorkFiles,
    bool SendErrorReply, bool MarkSeenOnError, bool IncludeTiming, string ReplyIntro,
    string ReplyFooter, string LoopHeader, bool RunOnce, string RunMode,
    OriginalMailAction OriginalMailAction, string ScheduleDays,
    TimeSpan WeekdayStart, TimeSpan WeekdayEnd,
    TimeSpan SaturdayStart, TimeSpan SaturdayEnd)
{
    public static Settings FromEnvironment(string cliRunMode)
    {
        string Req(string n) => Environment.GetEnvironmentVariable(n) ?? throw new InvalidOperationException($"ENV {n} fehlt.");
        string? GetOptional(string n) => Environment.GetEnvironmentVariable(n);
        string Get(string n, string d) => Environment.GetEnvironmentVariable(n) ?? d;
        int Int(string n, int d) => int.TryParse(Environment.GetEnvironmentVariable(n), out var x) ? x : d;
        bool Bool(string n, bool d) => bool.TryParse(Environment.GetEnvironmentVariable(n), out var x) ? x : d;
        SecureSocketOptions Sec(string n, SecureSocketOptions d)
        {
            var value = Environment.GetEnvironmentVariable(n);
            if (string.IsNullOrWhiteSpace(value)) return d;

            value = value.Trim().Replace("-", "", StringComparison.Ordinal).Replace("_", "", StringComparison.Ordinal);
            return value.ToUpperInvariant() switch
            {
                "SSLONCONNECT" => SecureSocketOptions.SslOnConnect,
                "STARTTLS" => SecureSocketOptions.StartTls,
                "STARTTLSWHENAVAILABLE" => SecureSocketOptions.StartTlsWhenAvailable,
                "AUTO" => SecureSocketOptions.Auto,
                "NONE" => SecureSocketOptions.None,
                _ => Enum.TryParse<SecureSocketOptions>(value, true, out var x) ? x : d
            };
        }

        var isWindows = RuntimeInformation.IsOSPlatform(OSPlatform.Windows);
        var osLabel = isWindows ? "Windows" : "Linux";

        string ResolveByOsRequired(string commonName, string windowsName, string linuxName)
            => ResolveByOsOptional(commonName, windowsName, linuxName) ?? throw new InvalidOperationException($"ENV {commonName} oder {windowsName}/{linuxName} fehlt.");

        string ResolveByOs(string commonName, string windowsName, string linuxName, string defaultValue)
            => ResolveByOsOptional(commonName, windowsName, linuxName) ?? defaultValue;

        string? ResolveByOsOptional(string commonName, string windowsName, string linuxName)
        {
            var osSpecific = isWindows ? GetOptional(windowsName) : GetOptional(linuxName);
            return !string.IsNullOrWhiteSpace(osSpecific) ? osSpecific : GetOptional(commonName);
        }

        var defaultWork = isWindows ? @".\data\work" : "/var/lib/cohear-mail/work";
        var defaultState = isWindows ? @".\data\state.json" : "/var/lib/cohear-mail/state.json";
        var defaultCohearBinary = isWindows ? "cohear.exe" : "cohear";
        var defaultFfmpegBinary = isWindows ? "ffmpeg.exe" : "ffmpeg";

        var work = Path.GetFullPath(ResolveByOs("WORK_DIR", "WORK_DIR_WINDOWS", "WORK_DIR_LINUX", defaultWork));
        var statePath = Path.GetFullPath(ResolveByOs("STATE_FILE", "STATE_FILE_WINDOWS", "STATE_FILE_LINUX", defaultState));
        var cohearBinary = ResolveByOs("COHEAR_BINARY", "COHEAR_BINARY_WINDOWS", "COHEAR_BINARY_LINUX", defaultCohearBinary);
        var modelPath = ResolveByOsRequired("COHEAR_MODEL_PATH", "COHEAR_MODEL_PATH_WINDOWS", "COHEAR_MODEL_PATH_LINUX");
        var ffmpegBinary = ResolveByOs("FFMPEG_BINARY", "FFMPEG_BINARY_WINDOWS", "FFMPEG_BINARY_LINUX", defaultFfmpegBinary);
        var runMode = cliRunMode;
        var pollSeconds = Int("POLL_SECONDS", Int("POLL_MINUTES", 23) * 60);
        var originalAction = Enum.TryParse<OriginalMailAction>(Get("ORIGINAL_MAIL_ACTION", "read"), true, out var action)
            ? action
            : throw new InvalidOperationException("ENV ORIGINAL_MAIL_ACTION muss read oder delete sein.");
        var allowedSenders = Get("ALLOWED_SENDER_LIST", "")
            .Split(new[] { ',', ';' }, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(x => x.Trim().Trim('<', '>'))
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        var keyword = Get("KEYWORD", GetOptional("MAIL_KEYWORD") ?? "");
        var returnToAddress = Get("RETURN_TO_ADDRESS", "");
        var returnToValue = Get("RETURN_TO", "ReplyTo").Trim();
        var returnTo = returnToValue.Equals("Static", StringComparison.OrdinalIgnoreCase) ||
                       returnToValue.Equals("Address", StringComparison.OrdinalIgnoreCase)
            ? (returnToValue.Equals("Static", StringComparison.OrdinalIgnoreCase) ? ReturnToMode.Static : ReturnToMode.Address)
            : Enum.TryParse<ReturnToMode>(returnToValue, true, out var parsedReturnTo)
                ? parsedReturnTo
                : throw new InvalidOperationException("ENV RETURN_TO muss From, ReplyTo oder Address/Static sein.");
        if ((returnTo == ReturnToMode.Address || returnTo == ReturnToMode.Static) && string.IsNullOrWhiteSpace(returnToAddress))
            throw new InvalidOperationException("ENV RETURN_TO_ADDRESS fehlt fuer RETURN_TO=Address oder Static.");
        static TimeSpan Time(string name, string defaultValue)
            => TimeSpan.TryParseExact(Environment.GetEnvironmentVariable(name) ?? defaultValue, @"hh\:mm", null, out var value)
                ? value
                : throw new InvalidOperationException($"ENV {name} muss im Format HH:mm sein.");

        Console.WriteLine($"Laufzeit erkannt: {osLabel}. Cohear={cohearBinary}, FFmpeg={ffmpegBinary}");

        return new Settings(
            Req("IMAP_HOST"), Int("IMAP_PORT", 993), Sec("IMAP_SECURITY", SecureSocketOptions.SslOnConnect), Get("IMAP_FOLDER", "INBOX"),
            Get("SMTP_HOST", Req("IMAP_HOST")), Int("SMTP_PORT", 465), Sec("SMTP_SECURITY", SecureSocketOptions.SslOnConnect),
            Req("MAIL_USERNAME"), Req("MAIL_PASSWORD"), Get("MAIL_FROM", Req("MAIL_USERNAME")), Get("MAIL_FROM_NAME", "Audio-Transkription"),
            allowedSenders, keyword, returnTo, returnToAddress,
            cohearBinary, modelPath, Get("COHEAR_LANGUAGE", "de"), Bool("COHEAR_CLEAN", true), Bool("COHEAR_INT8", false), Bool("COHEAR_CUDA", false),
            Int("COHEAR_THREADS", 0), Bool("COHEAR_NO_DITHER", false), Bool("COHEAR_TIMING", true), Int("COHEAR_TIMEOUT_SECONDS", 1800),
            ffmpegBinary, Int("FFMPEG_TIMEOUT_SECONDS", 300), Int("NORMALIZE_SAMPLE_RATE", 16000),
            Get("NORMALIZE_EXTENSIONS", ".wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Select(x => x.StartsWith('.') ? x.ToLowerInvariant() : "." + x.ToLowerInvariant()).ToHashSet(),
            pollSeconds, Bool("ONLY_UNREAD", true), Int("MAX_MESSAGES_PER_RUN", 20), Int("MAX_ATTACHMENT_MIB", 100) * 1024L * 1024L,
            Get("AUDIO_EXTENSIONS", ".wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Select(x => x.StartsWith('.') ? x.ToLowerInvariant() : "." + x.ToLowerInvariant()).ToHashSet(),
            work, statePath, Bool("KEEP_WORK_FILES", false),
            Bool("SEND_ERROR_REPLY", true), Bool("MARK_SEEN_ON_ERROR", false), Bool("INCLUDE_TIMING", false), Get("REPLY_INTRO", "Hier sind die automatisch erzeugten Transkripte:"),
            Get("REPLY_FOOTER", "Automatisch mit Cohere Transcribe 2 und cohear erstellt."), Get("LOOP_HEADER", "X-Cohear-Transcriber"),
            runMode == "once", runMode, originalAction, Get("SCHEDULE_DAYS", "Mon-Fri,Sat"),
            Time("SCHEDULE_WEEKDAY_START", "05:00"), Time("SCHEDULE_WEEKDAY_END", "22:00"),
            Time("SCHEDULE_SATURDAY_START", "05:00"), Time("SCHEDULE_SATURDAY_END", "17:00"));
    }
}
