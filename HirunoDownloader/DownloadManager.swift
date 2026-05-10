import Foundation
import Observation
import AppKit

@Observable
@MainActor
final class DownloadManager {
    enum Status: Equatable {
        case idle
        case running(String)
        case done(URL)
        case error(String)
    }

    var urlInput: String = ""
    var progress: Double = 0
    var status: Status = .idle
    var isRunning: Bool = false

    private var process: Process?
    private var stderrBuffer: String = ""
    private var resultPathFile: URL?
    private var lastSeenPasteboardChangeCount: Int = NSPasteboard.general.changeCount

    /// Called when the popover appears. If the clipboard has changed since the
    /// last time we looked AND it contains an http(s) URL, pre-fill the field.
    /// Doesn't clobber a download in progress, doesn't overwrite a result view.
    func autoFillFromClipboardIfNew() {
        guard !isRunning else { return }
        let pb = NSPasteboard.general
        let currentCount = pb.changeCount
        defer { lastSeenPasteboardChangeCount = currentCount }
        guard currentCount != lastSeenPasteboardChangeCount else { return }
        guard let raw = pb.string(forType: .string) else { return }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host?.contains(".") == true else { return }
        urlInput = trimmed
        if case .done = status { status = .idle }
        if case .error = status { status = .idle }
        progress = 0
    }

    private static let progressRegex: NSRegularExpression = {
        let pattern = #"\[download\]\s+([0-9]+(?:\.[0-9]+)?)%\s+of\s+~?\s*([^\s]+)\s+at\s+([^\s]+)"#
        return try! NSRegularExpression(pattern: pattern)
    }()

    func startDownload() {
        let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard URL(string: trimmed)?.scheme?.hasPrefix("http") == true else {
            status = .error("That doesn't look like a valid URL.")
            return
        }
        guard let ytdlp = BinaryLocator.ytDlp else {
            status = .error("Bundled yt-dlp binary not found. Run scripts/fetch-binaries.sh.")
            return
        }

        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
        let resultFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("hiruno-result-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: resultFile.path, contents: Data())
        resultPathFile = resultFile

        var args: [String] = [
            "--no-playlist",
            "--newline",
            "--progress",
            "--no-mtime",
            "--restrict-filenames",
            "-f", "bv*+ba/b",
            "--merge-output-format", "mp4",
            "-P", downloads.path,
            "-o", "%(title).200B [%(id)s].%(ext)s",
            "--print-to-file", "after_move:filepath", resultFile.path,
            trimmed
        ]
        if let ffmpeg = BinaryLocator.ffmpeg {
            args.insert(contentsOf: ["--ffmpeg-location", ffmpeg.path], at: 0)
        }

        let proc = Process()
        proc.executableURL = ytdlp
        proc.arguments = args

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe

        stderrBuffer = ""

        stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            for line in chunk.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
                let s = String(line)
                Task { @MainActor [weak self] in self?.handleStdoutLine(s) }
            }
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor [weak self] in self?.stderrBuffer.append(chunk) }
        }

        proc.terminationHandler = { [weak self] p in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in self?.handleTermination(exitCode: p.terminationStatus) }
        }

        do {
            try proc.run()
            process = proc
            isRunning = true
            progress = 0
            status = .running("Fetching…")
        } catch {
            status = .error("Failed to start yt-dlp: \(error.localizedDescription)")
        }
    }

    func cancel() {
        process?.terminate()
    }

    private func handleStdoutLine(_ line: String) {
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        if let match = Self.progressRegex.firstMatch(in: line, range: range),
           match.numberOfRanges >= 4,
           let pctRange = Range(match.range(at: 1), in: line),
           let sizeRange = Range(match.range(at: 2), in: line),
           let speedRange = Range(match.range(at: 3), in: line),
           let pct = Double(line[pctRange]) {
            progress = pct / 100.0
            status = .running("\(line[pctRange])% of \(line[sizeRange]) • \(line[speedRange])")
            return
        }
        if line.contains("[Merger]") {
            status = .running("Merging video + audio…")
        } else if line.contains("[ExtractAudio]") {
            status = .running("Extracting audio…")
        } else if line.contains("[FixupM3u8]") || line.contains("[FixupM4a]") || line.contains("[FixupTimestamp]") {
            status = .running("Finalizing…")
        } else if line.hasPrefix("[info]") || line.hasPrefix("[youtube]") || line.hasPrefix("[generic]") {
            status = .running("Fetching info…")
        }
    }

    private func handleTermination(exitCode: Int32) {
        isRunning = false
        let resultFile = resultPathFile
        resultPathFile = nil

        if exitCode == 0 {
            progress = 1.0
            if let resultFile,
               let contents = try? String(contentsOf: resultFile, encoding: .utf8) {
                let path = contents.trimmingCharacters(in: .whitespacesAndNewlines)
                if !path.isEmpty {
                    status = .done(URL(fileURLWithPath: path))
                    try? FileManager.default.removeItem(at: resultFile)
                    return
                }
            }
            status = .done(FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!)
        } else {
            let lastErr = stderrBuffer
                .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                .last(where: { $0.lowercased().contains("error") || $0.contains("ERROR") })
                .map(String.init)
            status = .error(lastErr ?? "yt-dlp exited with code \(exitCode).")
            if let resultFile { try? FileManager.default.removeItem(at: resultFile) }
        }
    }
}
