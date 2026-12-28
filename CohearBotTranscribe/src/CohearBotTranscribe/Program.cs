using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

Console.OutputEncoding = Encoding.UTF8;
var runMode = ParseRunMode(args);
if (runMode == "admin")
{
    await AdminServer.RunAsync(args);
    return;
}

LoadSecurityEnvironment();
var settings = Settings.FromEnvironment(runMode);
Directory.CreateDirectory(settings.WorkDir);
var logWriter = new DualOutputTextWriter(settings.WorkDir, Console.Out);
Console.SetOut(logWriter);
var errorLogWriter = new DualOutputTextWriter(settings.WorkDir, Console.Error, "ERROR");
Console.SetError(errorLogWriter);
var state = await State.LoadAsync(settings.StateFile);

var adapters = settings.ChannelConfigs
    .Select(cfg => new FolderJsonChannelAdapter(cfg))
    .Cast<IMessageChannelAdapter>()
    .ToList();

Console.WriteLine($"CohearBotTranscribe started. Mode={settings.RunMode}, interval={settings.PollSeconds}s, channels={string.Join(",", adapters.Select(x => x.Name))}");

using var shutdown = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; shutdown.Cancel(); };

if (settings.RunOnce)
{
    try { await ProcessAllAdaptersAsync(settings, state, adapters, shutdown.Token); }
    catch (OperationCanceledException) when (shutdown.IsCancellationRequested) { }
    catch (Exception ex) { Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] Run failed: {ex}"); }
    return;
}

while (!shutdown.IsCancellationRequested)
{
    if (IsWithinSchedule(settings, DateTime.Now))
    {
        try { await ProcessAllAdaptersAsync(settings, state, adapters, shutdown.Token); }
        catch (OperationCanceledException) when (shutdown.IsCancellationRequested) { }
        catch (Exception ex) { Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] Poll loop failure: {ex}"); }
    }
    else
    {
        Console.WriteLine($"[{DateTimeOffset.Now:u}] Outside configured schedule window.");
    }

    try { await Task.Delay(TimeSpan.FromSeconds(settings.PollSeconds), shutdown.Token); }
    catch (OperationCanceledException) { }
}

static async Task ProcessAllAdaptersAsync(Settings settings, State state, IReadOnlyList<IMessageChannelAdapter> adapters, CancellationToken ct)
{
    foreach (var adapter in adapters)
    {
        try
        {
            await ProcessAdapterAsync(settings, state, adapter, ct);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] Adapter {adapter.Name} failed: {ex.Message}");
        }
    }
}

static async Task ProcessAdapterAsync(Settings settings, State state, IMessageChannelAdapter adapter, CancellationToken ct)
{
    var pending = await adapter.ReceiveAsync(settings.MaxMessagesPerRun, ct);
    foreach (var message in pending.Take(settings.MaxMessagesPerRun))
    {
        var stateKey = $"{adapter.Name}:{message.MessageId}";
        if (state.Processed.Contains(stateKey))
        {
            await adapter.MarkProcessedAsync(message, ct);
            continue;
        }

        var workDir = Path.Combine(settings.WorkDir, $"{DateTime.UtcNow:yyyyMMddHHmmss}-{adapter.Name}-{SafeFileName(message.MessageId)}");
        Directory.CreateDirectory(workDir);
        var transcripts = new List<TranscriptResult>();

        try
        {
            foreach (var attachment in message.Attachments)
            {
                if (!File.Exists(attachment.SourcePath))
                    throw new InvalidOperationException($"Attachment does not exist: {attachment.SourcePath}");

                var ext = Path.GetExtension(attachment.FileName).ToLowerInvariant();
                if (!settings.SupportedMediaExtensions.Contains(ext))
                    throw new InvalidOperationException($"Unsupported media extension '{ext}' for file '{attachment.FileName}'.");

                var targetPath = Path.Combine(workDir, SafeFileName(attachment.FileName));
                File.Copy(attachment.SourcePath, targetPath, overwrite: true);

                var fileInfo = new FileInfo(targetPath);
                if (fileInfo.Length > settings.MaxAttachmentBytes)
                    throw new InvalidOperationException($"Attachment '{attachment.FileName}' exceeds MAX_ATTACHMENT_MIB.");

                var normalized = await NormalizeMediaAsync(settings, targetPath, ct);
                transcripts.Add(await TranscribeAsync(settings, attachment.FileName, normalized, ct));
            }

            var reply = ReplyEnvelope.FromSuccess(message, settings.ReplyIntro, settings.ReplyFooter, transcripts);
            await adapter.SendReplyAsync(message, reply, ct);
            state.Processed.Add(stateKey);
            await state.SaveAsync(settings.StateFile, ct);
            await adapter.MarkProcessedAsync(message, ct);
            Console.WriteLine($"[{DateTimeOffset.Now:u}] {adapter.Name}:{message.MessageId} processed ({transcripts.Count} attachment(s)).");
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[{DateTimeOffset.Now:u}] {adapter.Name}:{message.MessageId} failed: {ex.Message}");
            if (settings.SendErrorReply)
            {
                var errorReply = ReplyEnvelope.FromError(message, ex.Message, settings.ReplyFooter);
                await adapter.SendReplyAsync(message, errorReply, ct);
            }
            await adapter.MarkFailedAsync(message, ex.Message, ct);
        }
        finally
        {
            if (!settings.KeepWorkFiles)
            {
                try { Directory.Delete(workDir, true); } catch { }
            }
        }
    }
}

static async Task<TranscriptResult> TranscribeAsync(Settings settings, string fileName, string normalizedPath, CancellationToken ct)
{
    var args = new List<string> { "--model", settings.ModelPath };
    if (!string.IsNullOrWhiteSpace(settings.Language) && !settings.Language.Equals("auto", StringComparison.OrdinalIgnoreCase))
    {
        args.Add("--language");
        args.Add(settings.Language);
    }
    if (settings.Clean) args.Add("--clean");
    if (settings.Int8) args.Add("--int8");
    if (settings.Cuda) args.Add("--cuda");
    if (settings.Threads > 0) { args.Add("--threads"); args.Add(settings.Threads.ToString()); }
    if (settings.NoDither) args.Add("--no-dither");
    if (settings.Timing) args.Add("--timing");
    args.Add(normalizedPath);

    var (stdOut, stdErr, exitCode) = await RunProcessAsync(settings.CohearBinary, args, settings.CohearTimeoutSeconds, "cohear", ct);
    if (exitCode != 0)
        throw new InvalidOperationException($"cohear exited with code {exitCode}: {stdErr.Trim()}");

    var transcript = stdOut.Trim();
    if (string.IsNullOrWhiteSpace(transcript))
        throw new InvalidOperationException("cohear returned an empty transcript.");

    return new TranscriptResult(fileName, transcript, stdErr.Trim());
}

static async Task<string> NormalizeMediaAsync(Settings settings, string inputPath, CancellationToken ct)
{
    var ext = Path.GetExtension(inputPath).ToLowerInvariant();
    if (!settings.NormalizeExtensions.Contains(ext))
        return inputPath;

    var outputPath = Path.Combine(Path.GetDirectoryName(inputPath) ?? ".", $"{Path.GetFileNameWithoutExtension(inputPath)}.normalized.wav");
    var args = new[]
    {
        "-y",
        "-i", inputPath,
        "-vn",
        "-acodec", "pcm_s16le",
        "-ac", "1",
        "-ar", settings.NormalizeSampleRate.ToString(),
        outputPath
    };

    var (_, stdErr, exitCode) = await RunProcessAsync(settings.FfmpegBinary, args, settings.FfmpegTimeoutSeconds, "ffmpeg", ct);
    if (exitCode != 0)
        throw new InvalidOperationException($"ffmpeg exited with code {exitCode}: {stdErr.Trim()}");
    return outputPath;
}

static async Task<(string StdOut, string StdErr, int ExitCode)> RunProcessAsync(
    string binary,
    IEnumerable<string> args,
    int timeoutSeconds,
    string processLabel,
    CancellationToken ct)
{
    var psi = new ProcessStartInfo(binary)
    {
        RedirectStandardOutput = true,
        RedirectStandardError = true,
        UseShellExecute = false
    };
    foreach (var arg in args) psi.ArgumentList.Add(arg);

    using var process = Process.Start(psi) ?? throw new InvalidOperationException($"{processLabel} could not be started: {binary}");
    var stdOutTask = process.StandardOutput.ReadToEndAsync(ct);
    var stdErrTask = process.StandardError.ReadToEndAsync(ct);
    using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
    timeout.CancelAfter(TimeSpan.FromSeconds(timeoutSeconds));

    try
    {
        await process.WaitForExitAsync(timeout.Token);
    }
    catch (OperationCanceledException)
    {
        try { process.Kill(true); } catch { }
        throw new TimeoutException($"{processLabel} timeout reached.");
    }

    return (await stdOutTask, await stdErrTask, process.ExitCode);
}

static bool IsWithinSchedule(Settings settings, DateTime now)
{
    var day = now.DayOfWeek;
    var time = now.TimeOfDay;
    var schedule = settings.ScheduleDays.ToLowerInvariant();

    if (day == DayOfWeek.Saturday)
        return schedule.Contains("sat") && time >= settings.SaturdayStart && time <= settings.SaturdayEnd;

    if (day is >= DayOfWeek.Monday and <= DayOfWeek.Friday)
        return (schedule.Contains("mon-fri") || schedule.Contains("weekday"))
               && time >= settings.WeekdayStart && time <= settings.WeekdayEnd;

    return schedule.Contains("sun") && time >= settings.WeekdayStart && time <= settings.WeekdayEnd;
}

static string ParseRunMode(string[] args)
{
    for (var i = 0; i < args.Length; i++)
    {
        if (args[i].Equals("--once", StringComparison.OrdinalIgnoreCase) || args[i].Equals("once", StringComparison.OrdinalIgnoreCase)) return "once";
        if (args[i].Equals("--daemon", StringComparison.OrdinalIgnoreCase) || args[i].Equals("daemon", StringComparison.OrdinalIgnoreCase)) return "daemon";
        if (args[i].Equals("--admin", StringComparison.OrdinalIgnoreCase) || args[i].Equals("admin", StringComparison.OrdinalIgnoreCase)) return "admin";
        if (args[i].Equals("--mode", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
        {
            var value = args[++i];
            if (value.Equals("once", StringComparison.OrdinalIgnoreCase)) return "once";
            if (value.Equals("daemon", StringComparison.OrdinalIgnoreCase)) return "daemon";
            if (value.Equals("admin", StringComparison.OrdinalIgnoreCase)) return "admin";
            throw new ArgumentException("Argument --mode must be daemon, once or admin.");
        }
    }
    return "daemon";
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
    if (string.IsNullOrWhiteSpace(keyPath) || !File.Exists(keyPath)) return;

    using var rsa = RSA.Create();
    rsa.ImportFromPem(File.ReadAllText(keyPath));
    foreach (var name in new[] { "WHATSAPP_TOKEN", "THREEMA_TOKEN", "DISCORD_TOKEN", "MAIL_PASSWORD", "MAIL_USERNAME", "IMAP_PASSWORD", "SMTP_PASSWORD" })
    {
        var encrypted = Environment.GetEnvironmentVariable(name);
        if (string.IsNullOrWhiteSpace(encrypted) || !encrypted.StartsWith("RSA4096:", StringComparison.Ordinal)) continue;
        var cipherText = Convert.FromBase64String(encrypted["RSA4096:".Length..]);
        var plainText = rsa.Decrypt(cipherText, RSAEncryptionPadding.OaepSHA256);
        Environment.SetEnvironmentVariable(name, Encoding.UTF8.GetString(plainText));
    }
}

static string SafeFileName(string name)
{
    var cleaned = Path.GetFileName(name);
    foreach (var ch in Path.GetInvalidFileNameChars()) cleaned = cleaned.Replace(ch, '_');
    return string.IsNullOrWhiteSpace(cleaned) ? "media.bin" : cleaned;
}

sealed record TranscriptResult(string FileName, string Text, string Diagnostics);

sealed record ReplyEnvelope(
    string MessageId,
    string ConversationId,
    string Sender,
    bool Success,
    string Body,
    IReadOnlyList<TranscriptResult> Transcripts)
{
    public static ReplyEnvelope FromSuccess(InboundMessage message, string intro, string footer, IReadOnlyList<TranscriptResult> transcripts)
    {
        var body = new StringBuilder();
        body.AppendLine(intro).AppendLine();
        foreach (var transcript in transcripts)
        {
            body.AppendLine($"--- {transcript.FileName} ---");
            body.AppendLine(transcript.Text).AppendLine();
        }
        body.AppendLine(footer);
        return new ReplyEnvelope(message.MessageId, message.ConversationId, message.Sender, true, body.ToString(), transcripts);
    }

    public static ReplyEnvelope FromError(InboundMessage message, string error, string footer)
    {
        var body = $"Transcription failed.\n\nError: {error}\n\n{footer}";
        return new ReplyEnvelope(message.MessageId, message.ConversationId, message.Sender, false, body, Array.Empty<TranscriptResult>());
    }
}

sealed record InboundAttachment(string SourcePath, string FileName, string? MimeType);

sealed record InboundMessage(
    string AdapterName,
    string MessageId,
    string ConversationId,
    string Sender,
    string SourceRecordPath,
    IReadOnlyList<InboundAttachment> Attachments);

interface IMessageChannelAdapter
{
    string Name { get; }
    Task<IReadOnlyList<InboundMessage>> ReceiveAsync(int maxMessages, CancellationToken ct);
    Task SendReplyAsync(InboundMessage source, ReplyEnvelope reply, CancellationToken ct);
    Task MarkProcessedAsync(InboundMessage source, CancellationToken ct);
    Task MarkFailedAsync(InboundMessage source, string reason, CancellationToken ct);
}

sealed record ChannelConfig(
    string Name,
    bool Enabled,
    string InboxDir,
    string ProcessedDir,
    string FailedDir,
    string OutboxDir);

sealed class FolderJsonChannelAdapter(ChannelConfig config) : IMessageChannelAdapter
{
    public string Name => config.Name;

    public Task<IReadOnlyList<InboundMessage>> ReceiveAsync(int maxMessages, CancellationToken ct)
    {
        if (!config.Enabled) return Task.FromResult<IReadOnlyList<InboundMessage>>(Array.Empty<InboundMessage>());

        Directory.CreateDirectory(config.InboxDir);
        Directory.CreateDirectory(config.ProcessedDir);
        Directory.CreateDirectory(config.FailedDir);
        Directory.CreateDirectory(config.OutboxDir);

        var messages = new List<InboundMessage>();
        foreach (var path in Directory.EnumerateFiles(config.InboxDir, "*.json").Take(maxMessages))
        {
            ct.ThrowIfCancellationRequested();
            var payload = JsonSerializer.Deserialize<InboundPayload>(
                File.ReadAllText(path),
                new JsonSerializerOptions { PropertyNameCaseInsensitive = true })
                ?? throw new InvalidOperationException($"Could not parse connector payload: {path}");
            if (string.IsNullOrWhiteSpace(payload.MessageId))
                throw new InvalidOperationException($"Payload has no messageId: {path}");

            var attachments = (payload.Attachments ?? new List<InboundPayloadAttachment>())
                .Where(x => !string.IsNullOrWhiteSpace(x.Path))
                .Select(x =>
                {
                    var attachmentPath = ResolvePath(path, x.Path!);
                    return new InboundAttachment(
                        attachmentPath,
                        string.IsNullOrWhiteSpace(x.Name) ? Path.GetFileName(attachmentPath) : x.Name!,
                        x.MimeType);
                })
                .ToList();

            messages.Add(new InboundMessage(
                config.Name,
                payload.MessageId!,
                payload.ConversationId ?? payload.MessageId!,
                payload.Sender ?? "unknown",
                path,
                attachments));
        }

        return Task.FromResult<IReadOnlyList<InboundMessage>>(messages);
    }

    public Task SendReplyAsync(InboundMessage source, ReplyEnvelope reply, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        Directory.CreateDirectory(config.OutboxDir);
        var replyName = $"{DateTime.UtcNow:yyyyMMddHHmmss}-{SanitizeFileName(source.MessageId)}-reply.json";
        var replyPath = Path.Combine(config.OutboxDir, replyName);
        var json = JsonSerializer.Serialize(reply, new JsonSerializerOptions { WriteIndented = true });
        File.WriteAllText(replyPath, json);
        return Task.CompletedTask;
    }

    public Task MarkProcessedAsync(InboundMessage source, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        MoveTo(source.SourceRecordPath, config.ProcessedDir);
        return Task.CompletedTask;
    }

    public Task MarkFailedAsync(InboundMessage source, string reason, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        MoveTo(source.SourceRecordPath, config.FailedDir);
        var reasonPath = Path.Combine(config.FailedDir, $"{Path.GetFileNameWithoutExtension(source.SourceRecordPath)}.error.txt");
        File.WriteAllText(reasonPath, reason);
        return Task.CompletedTask;
    }

    private static string ResolvePath(string payloadPath, string candidate)
    {
        if (Path.IsPathRooted(candidate)) return candidate;
        var payloadDirectory = Path.GetDirectoryName(payloadPath) ?? ".";
        return Path.GetFullPath(Path.Combine(payloadDirectory, candidate));
    }

    private static void MoveTo(string sourcePath, string targetDir)
    {
        Directory.CreateDirectory(targetDir);
        var target = Path.Combine(targetDir, Path.GetFileName(sourcePath));
        if (File.Exists(target))
            target = Path.Combine(targetDir, $"{DateTime.UtcNow:yyyyMMddHHmmssfff}-{Path.GetFileName(sourcePath)}");
        File.Move(sourcePath, target, overwrite: false);
    }

    private static string SanitizeFileName(string name)
    {
        var cleaned = Path.GetFileName(name);
        foreach (var ch in Path.GetInvalidFileNameChars()) cleaned = cleaned.Replace(ch, '_');
        return string.IsNullOrWhiteSpace(cleaned) ? "message" : cleaned;
    }

    private sealed record InboundPayload(
        string? MessageId,
        string? ConversationId,
        string? Sender,
        List<InboundPayloadAttachment>? Attachments);

    private sealed record InboundPayloadAttachment(
        string? Path,
        string? Name,
        string? MimeType);
}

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
        _logPath = Path.Combine(workDir, "cohear-bot.log");
        Directory.CreateDirectory(workDir);
    }

    public override Encoding Encoding => _console.Encoding;
    public override void Write(char value) => _console.Write(value);
    public override void Flush() => _console.Flush();

    public override void Write(string? value)
    {
        _console.Write(value);
        if (!string.IsNullOrEmpty(value)) Append(value);
    }

    public override void WriteLine(string? value)
    {
        _console.WriteLine(value);
        Append(value);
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

sealed class State
{
    public HashSet<string> Processed { get; set; } = new(StringComparer.Ordinal);

    public static async Task<State> LoadAsync(string path)
        => File.Exists(path)
            ? JsonSerializer.Deserialize<State>(await File.ReadAllTextAsync(path)) ?? new State()
            : new State();

    public async Task SaveAsync(string path, CancellationToken ct)
    {
        var tmp = path + ".tmp";
        Directory.CreateDirectory(Path.GetDirectoryName(path) ?? ".");
        await File.WriteAllTextAsync(tmp, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }), ct);
        File.Move(tmp, path, true);
    }
}

sealed record Settings(
    string CohearBinary,
    string ModelPath,
    string Language,
    bool Clean,
    bool Int8,
    bool Cuda,
    int Threads,
    bool NoDither,
    bool Timing,
    int CohearTimeoutSeconds,
    string FfmpegBinary,
    int FfmpegTimeoutSeconds,
    int NormalizeSampleRate,
    HashSet<string> NormalizeExtensions,
    HashSet<string> SupportedMediaExtensions,
    int PollSeconds,
    int MaxMessagesPerRun,
    long MaxAttachmentBytes,
    string WorkDir,
    string StateFile,
    bool KeepWorkFiles,
    bool SendErrorReply,
    string ReplyIntro,
    string ReplyFooter,
    bool RunOnce,
    string RunMode,
    string ScheduleDays,
    TimeSpan WeekdayStart,
    TimeSpan WeekdayEnd,
    TimeSpan SaturdayStart,
    TimeSpan SaturdayEnd,
    IReadOnlyList<ChannelConfig> ChannelConfigs)
{
    public static Settings FromEnvironment(string runMode)
    {
        string? Optional(string name) => Environment.GetEnvironmentVariable(name);
        string Get(string name, string defaultValue) => Optional(name) ?? defaultValue;
        int Int(string name, int defaultValue) => int.TryParse(Optional(name), out var value) ? value : defaultValue;
        bool Bool(string name, bool defaultValue) => bool.TryParse(Optional(name), out var value) ? value : defaultValue;
        static TimeSpan ParseTime(string name, string defaultValue)
            => TimeSpan.TryParseExact(Environment.GetEnvironmentVariable(name) ?? defaultValue, @"hh\:mm", null, out var value)
                ? value
                : throw new InvalidOperationException($"ENV {name} must use HH:mm.");

        var isWindows = RuntimeInformation.IsOSPlatform(OSPlatform.Windows);
        string ResolveByOsRequired(string common, string windows, string linux)
            => ResolveByOsOptional(common, windows, linux) ?? throw new InvalidOperationException($"Missing ENV {common} or {windows}/{linux}.");
        string ResolveByOs(string common, string windows, string linux, string fallback)
            => ResolveByOsOptional(common, windows, linux) ?? fallback;
        string? ResolveByOsOptional(string common, string windows, string linux)
        {
            var osSpecific = isWindows ? Optional(windows) : Optional(linux);
            return !string.IsNullOrWhiteSpace(osSpecific) ? osSpecific : Optional(common);
        }

        var defaultWork = isWindows ? @".\data\work" : "/var/lib/cohear-bot/work";
        var defaultState = isWindows ? @".\data\state.json" : "/var/lib/cohear-bot/state.json";
        var defaultCohearBinary = isWindows ? "cohear.exe" : "cohear";
        var defaultFfmpegBinary = isWindows ? "ffmpeg.exe" : "ffmpeg";

        var workDir = Path.GetFullPath(ResolveByOs("WORK_DIR", "WORK_DIR_WINDOWS", "WORK_DIR_LINUX", defaultWork));
        var stateFile = Path.GetFullPath(ResolveByOs("STATE_FILE", "STATE_FILE_WINDOWS", "STATE_FILE_LINUX", defaultState));
        var cohearBinary = ResolveByOs("COHEAR_BINARY", "COHEAR_BINARY_WINDOWS", "COHEAR_BINARY_LINUX", defaultCohearBinary);
        var modelPath = ResolveByOsRequired("COHEAR_MODEL_PATH", "COHEAR_MODEL_PATH_WINDOWS", "COHEAR_MODEL_PATH_LINUX");
        var ffmpegBinary = ResolveByOs("FFMPEG_BINARY", "FFMPEG_BINARY_WINDOWS", "FFMPEG_BINARY_LINUX", defaultFfmpegBinary);

        var audioExtensions = Get("AUDIO_EXTENSIONS", ".wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma");
        var videoExtensions = Get("VIDEO_EXTENSIONS", ".mp4,.mov,.mkv,.webm,.avi,.m4v");
        var supportedMedia = MergeExtensions(audioExtensions, videoExtensions);
        var normalizeExtensions = MergeExtensions(Get("NORMALIZE_EXTENSIONS", $"{audioExtensions},{videoExtensions}"));

        var channelsBaseDir = Get("CHANNELS_BASE_DIR", Path.Combine(workDir, "..", "channels"));
        var channelConfigs = new[] { "whatsapp", "threema", "discord" }
            .Select(name => BuildChannelConfig(name, channelsBaseDir))
            .Where(x => x.Enabled)
            .ToList();

        if (channelConfigs.Count == 0)
            throw new InvalidOperationException("No channel adapters enabled. Enable at least one of WHATSAPP_ENABLED, THREEMA_ENABLED, DISCORD_ENABLED.");

        return new Settings(
            cohearBinary,
            modelPath,
            Get("COHEAR_LANGUAGE", "de"),
            Bool("COHEAR_CLEAN", true),
            Bool("COHEAR_INT8", false),
            Bool("COHEAR_CUDA", false),
            Int("COHEAR_THREADS", 0),
            Bool("COHEAR_NO_DITHER", false),
            Bool("COHEAR_TIMING", true),
            Int("COHEAR_TIMEOUT_SECONDS", 1800),
            ffmpegBinary,
            Int("FFMPEG_TIMEOUT_SECONDS", 300),
            Int("NORMALIZE_SAMPLE_RATE", 16000),
            normalizeExtensions,
            supportedMedia,
            Int("POLL_SECONDS", Int("POLL_MINUTES", 23) * 60),
            Int("MAX_MESSAGES_PER_RUN", 20),
            Int("MAX_ATTACHMENT_MIB", 100) * 1024L * 1024L,
            workDir,
            stateFile,
            Bool("KEEP_WORK_FILES", false),
            Bool("SEND_ERROR_REPLY", true),
            Get("REPLY_INTRO", "Here are the generated transcripts:"),
            Get("REPLY_FOOTER", "Automatically generated by CohearBotTranscribe."),
            runMode == "once",
            runMode,
            Get("SCHEDULE_DAYS", "Mon-Fri,Sat"),
            ParseTime("SCHEDULE_WEEKDAY_START", "05:00"),
            ParseTime("SCHEDULE_WEEKDAY_END", "22:00"),
            ParseTime("SCHEDULE_SATURDAY_START", "05:00"),
            ParseTime("SCHEDULE_SATURDAY_END", "17:00"),
            channelConfigs);
    }

    private static ChannelConfig BuildChannelConfig(string name, string channelsBaseDir)
    {
        var prefix = name.ToUpperInvariant();
        var enabled = bool.TryParse(Environment.GetEnvironmentVariable($"{prefix}_ENABLED"), out var parsed)
            ? parsed
            : true;

        var baseDir = Environment.GetEnvironmentVariable($"{prefix}_BASE_DIR")
                      ?? Path.Combine(channelsBaseDir, name);

        var inbox = Environment.GetEnvironmentVariable($"{prefix}_INBOX_DIR")
                    ?? Path.Combine(baseDir, "inbox");
        var processed = Environment.GetEnvironmentVariable($"{prefix}_PROCESSED_DIR")
                        ?? Path.Combine(baseDir, "processed");
        var failed = Environment.GetEnvironmentVariable($"{prefix}_FAILED_DIR")
                     ?? Path.Combine(baseDir, "failed");
        var outbox = Environment.GetEnvironmentVariable($"{prefix}_OUTBOX_DIR")
                     ?? Path.Combine(baseDir, "outbox");

        return new ChannelConfig(name, enabled, Path.GetFullPath(inbox), Path.GetFullPath(processed), Path.GetFullPath(failed), Path.GetFullPath(outbox));
    }

    private static HashSet<string> MergeExtensions(params string[] values)
    {
        var result = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var value in values)
        {
            foreach (var entry in value.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
            {
                var normalized = entry.StartsWith('.') ? entry.ToLowerInvariant() : "." + entry.ToLowerInvariant();
                result.Add(normalized);
            }
        }
        return result;
    }
}
