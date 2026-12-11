using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using MailKit;
using MailKit.Net.Imap;
using MailKit.Net.Smtp;
using MailKit.Search;
using MailKit.Security;
using MimeKit;

Console.OutputEncoding = Encoding.UTF8;
var cfg = Settings.FromEnvironment();
Directory.CreateDirectory(cfg.WorkDir);
var state = await State.LoadAsync(cfg.StateFile);

Console.WriteLine($"Cohear Mail Transcriber gestartet. IMAP={cfg.ImapHost}:{cfg.ImapPort}, Ordner={cfg.ImapFolder}, Intervall={cfg.PollSeconds}s");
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
    try { await ProcessMailboxAsync(cfg, state, shutdown.Token); }
    catch (OperationCanceledException) when (shutdown.IsCancellationRequested) { }
    catch (Exception ex) { Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] Fehler: {ex}"); }

    try { await Task.Delay(TimeSpan.FromSeconds(cfg.PollSeconds), shutdown.Token); }
    catch (OperationCanceledException) { }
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

        var sender = message.ReplyTo.Mailboxes.FirstOrDefault() ?? message.From.Mailboxes.FirstOrDefault();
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
            await folder.AddFlagsAsync(uid, MessageFlags.Answered | MessageFlags.Seen, true, ct);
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

sealed record TranscriptResult(string FileName, string Text, string Diagnostics);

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
    string CohearBinary, string ModelPath, string Language, bool Clean, bool Int8, bool Cuda,
    int Threads, bool NoDither, bool Timing, int CohearTimeoutSeconds,
    string FfmpegBinary, int FfmpegTimeoutSeconds, int NormalizeSampleRate, HashSet<string> NormalizeExtensions,
    int PollSeconds, bool OnlyUnread, int MaxMessagesPerRun, long MaxAttachmentBytes,
    HashSet<string> AudioExtensions, string WorkDir, string StateFile, bool KeepWorkFiles,
    bool SendErrorReply, bool MarkSeenOnError, bool IncludeTiming, string ReplyIntro,
    string ReplyFooter, string LoopHeader, bool RunOnce)
{
    public static Settings FromEnvironment()
    {
        string Req(string n) => Environment.GetEnvironmentVariable(n) ?? throw new InvalidOperationException($"ENV {n} fehlt.");
        string? GetOptional(string n) => Environment.GetEnvironmentVariable(n);
        string Get(string n, string d) => Environment.GetEnvironmentVariable(n) ?? d;
        int Int(string n, int d) => int.TryParse(Environment.GetEnvironmentVariable(n), out var x) ? x : d;
        bool Bool(string n, bool d) => bool.TryParse(Environment.GetEnvironmentVariable(n), out var x) ? x : d;
        SecureSocketOptions Sec(string n, SecureSocketOptions d) => Enum.TryParse<SecureSocketOptions>(Environment.GetEnvironmentVariable(n), true, out var x) ? x : d;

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

        Console.WriteLine($"Laufzeit erkannt: {osLabel}. Cohear={cohearBinary}, FFmpeg={ffmpegBinary}");

        return new Settings(
            Req("IMAP_HOST"), Int("IMAP_PORT", 993), Sec("IMAP_SECURITY", SecureSocketOptions.SslOnConnect), Get("IMAP_FOLDER", "INBOX"),
            Get("SMTP_HOST", Req("IMAP_HOST")), Int("SMTP_PORT", 465), Sec("SMTP_SECURITY", SecureSocketOptions.SslOnConnect),
            Req("MAIL_USERNAME"), Req("MAIL_PASSWORD"), Get("MAIL_FROM", Req("MAIL_USERNAME")), Get("MAIL_FROM_NAME", "Audio-Transkription"),
            cohearBinary, modelPath, Get("COHEAR_LANGUAGE", "de"), Bool("COHEAR_CLEAN", true), Bool("COHEAR_INT8", false), Bool("COHEAR_CUDA", false),
            Int("COHEAR_THREADS", 0), Bool("COHEAR_NO_DITHER", false), Bool("COHEAR_TIMING", true), Int("COHEAR_TIMEOUT_SECONDS", 1800),
            ffmpegBinary, Int("FFMPEG_TIMEOUT_SECONDS", 300), Int("NORMALIZE_SAMPLE_RATE", 16000),
            Get("NORMALIZE_EXTENSIONS", ".wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Select(x => x.StartsWith('.') ? x.ToLowerInvariant() : "." + x.ToLowerInvariant()).ToHashSet(),
            Int("POLL_SECONDS", 1200), Bool("ONLY_UNREAD", true), Int("MAX_MESSAGES_PER_RUN", 20), Int("MAX_ATTACHMENT_MIB", 100) * 1024L * 1024L,
            Get("AUDIO_EXTENSIONS", ".wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Select(x => x.StartsWith('.') ? x.ToLowerInvariant() : "." + x.ToLowerInvariant()).ToHashSet(),
            work, statePath, Bool("KEEP_WORK_FILES", false),
            Bool("SEND_ERROR_REPLY", true), Bool("MARK_SEEN_ON_ERROR", false), Bool("INCLUDE_TIMING", false), Get("REPLY_INTRO", "Hier sind die automatisch erzeugten Transkripte:"),
            Get("REPLY_FOOTER", "Automatisch mit Cohere Transcribe 2 und cohear erstellt."), Get("LOOP_HEADER", "X-Cohear-Transcriber"), Bool("RUN_ONCE", false));
    }
}
