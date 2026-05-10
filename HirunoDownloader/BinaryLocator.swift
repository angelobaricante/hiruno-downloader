import Foundation

enum BinaryLocator {
    static var ytDlp: URL? { resource(named: "yt-dlp_macos") }
    static var ffmpeg: URL? { resource(named: "ffmpeg") }

    private static func resource(named name: String) -> URL? {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil) else {
            return nil
        }
        ensureExecutable(at: url)
        return url
    }

    private static func ensureExecutable(at url: URL) {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let perms = attrs[.posixPermissions] as? NSNumber else {
            return
        }
        if perms.uint16Value & 0o111 == 0 {
            try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: url.path)
        }
    }
}
