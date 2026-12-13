import Foundation
import CryptoKit

enum ModelStore {
    struct Asset {
        let path: String
        let source: URL
        let digest: String
        let size: Int64
        init(_ path: String, _ base: String, _ bytes: Int64, _ sha: String) {
            self.path = path
            self.size = bytes
            self.digest = sha
            source = URL(string: "https://huggingface.co/Amanvir/" + base + "/" + String(path.split(separator:"/").last!))!
        }
    }

    static let vsr = "LRS3_V_WER19.1/resolve/c0b413f56b164565865a63f00774ee55a9738cc5"
    static let lm = "lm_en_subword/resolve/f4e39b6d0904b2a900c53a2fff0377796c797bdc"
    static let assets = [
        Asset("vsr/model.json", vsr, 5512, "e062e8c58579f54cb51087e639e674781189809905db4162efe0fe1325356d4f"),
        Asset("lm/model.json", lm, 951, "6e2d2004e4066af3e5a3d74c53b0d648fd53904da07178671d1cbe28a206d548"),
        Asset("lm/model.pth", lm, 215076928, "c75aa39020dec98f432c8689b145d3f4cc407d4daa90a0c64202386c34f83c18"),
        Asset("vsr/model.pth", vsr, 1001908942, "e740cef369abeabd0ba2c18e37a0661342e1d94d432d6caa77755a11821d8fe3")
    ]
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Sotto/Models-v1", isDirectory: true)

    static func valid(_ path: URL, _ asset: Asset) throws -> Bool {
        let stream = try FileHandle(forReadingFrom: path)
        defer { try? stream.close() }
        guard try stream.seekToEnd() == UInt64(asset.size) else { return false }
        try stream.seek(toOffset: 0)
        var hash = SHA256()
        while let data = try stream.read(upToCount: 1024*1024), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format:"%02x", $0) }.joined() == asset.digest
    }

    static func prepare(at root: URL, download: Bool, status: @escaping @MainActor (String) -> Void) async throws -> Bool {
        let fm = FileManager.default
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 3600
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        for (i, item) in assets.enumerated() {
            let destination = root.appendingPathComponent(item.path)
            if (try? valid(destination, item)) == true { continue }
            guard download else { return false }
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            let size = item.size < 1_000_000 ? "configuration" : "\(item.size/1_000_000) MB"
            await status("Downloading file \(i+1) of 4 · \(size)")
            let progress = Task { @MainActor in
                guard item.size >= 1_000_000 else { return }
                while !Task.isCancelled {
                    try await Task.sleep(nanoseconds: 450_000_000)
                    let tasks = await session.allTasks
                    guard !Task.isCancelled, let current = tasks.first else { continue }
                    let received = max(0, current.countOfBytesReceived)
                    let pct = min(100, received * 100 / item.size)
                    status("File \(i+1) of 4 · \(pct)% · \(received / 1_000_000) of \(item.size / 1_000_000) MB")
                }
            }
            defer { progress.cancel() }
            let (tmp,response) = try await session.download(from: item.source)
            progress.cancel()
            defer { try? fm.removeItem(at: tmp) }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, response.url?.scheme == "https" else {
                throw ReadIssue("Model download failed. Check your connection and try again.")
            }
            await status("Verifying file \(i+1) of 4…")
            guard try valid(tmp,item) else { throw ReadIssue("File verification failed. Please retry.") }
            if fm.fileExists(atPath: destination.path) {
                _ = try fm.replaceItemAt(destination, withItemAt: tmp)
            } else { try fm.moveItem(at: tmp, to: destination) }
        }
        return true
    }
}
