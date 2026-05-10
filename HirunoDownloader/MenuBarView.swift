import SwiftUI
import AppKit

struct MenuBarView: View {
    @Bindable var manager: DownloadManager
    @FocusState private var urlFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Hiruno Downloader")
                    .font(.headline)
                Spacer()
            }

            HStack(spacing: 6) {
                TextField("Paste video URL…", text: $manager.urlInput)
                    .textFieldStyle(.roundedBorder)
                    .focused($urlFieldFocused)
                    .onSubmit { manager.startDownload() }
                    .disabled(manager.isRunning)

                Button {
                    if let s = NSPasteboard.general.string(forType: .string) {
                        manager.urlInput = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                }
                .help("Paste from clipboard")
                .disabled(manager.isRunning)
            }

            HStack {
                Button {
                    manager.startDownload()
                } label: {
                    Label(manager.isRunning ? "Downloading…" : "Download",
                          systemImage: "arrow.down.to.line")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(manager.isRunning || manager.urlInput.trimmingCharacters(in: .whitespaces).isEmpty)

                if manager.isRunning {
                    Button(role: .destructive) {
                        manager.cancel()
                    } label: {
                        Image(systemName: "stop.fill")
                    }
                    .help("Cancel download")
                }
            }

            if manager.isRunning || manager.progress > 0 {
                ProgressView(value: manager.progress)
                    .progressViewStyle(.linear)
            }

            statusLine

            if case .done(let url) = manager.status {
                HStack {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Open", systemImage: "play.rectangle")
                    }
                }
            }

            Divider()

            HStack {
                Text("Saves to ~/Downloads")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .frame(width: 360)
        .onAppear {
            manager.autoFillFromClipboardIfNew()
            urlFieldFocused = true
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch manager.status {
        case .idle:
            EmptyView()
        case .running(let text):
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        case .done(let url):
            Text("Saved \(url.lastPathComponent)")
                .font(.caption)
                .foregroundStyle(.green)
                .lineLimit(2)
                .truncationMode(.middle)
        case .error(let message):
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
                .lineLimit(3)
        }
    }
}
