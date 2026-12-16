import Foundation
import Darwin

struct Reading: Decodable {
    var device: String?
    var choices: [String]?
    var ms: Int
    var personal: Bool?
    var report: TuningReport?
    var issue: String?
}

struct TuningReport: Decodable {
    var kept: Bool
    var before: Int
    var after: Int
    var words: Int
}

struct Phrase {
    let text: String
    let pixels: Data
}

enum Location {
    static var root: URL {
        if Bundle.main.bundleURL.pathExtension == "app" {
            if let path = Bundle.main.object(forInfoDictionaryKey: "SottoLocation") as? String {
                return URL(fileURLWithPath: path)
            }
            return Bundle.main.resourceURL!.appendingPathComponent("Local")
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    }
    static var bundledModels: Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent("Models/vsr/model.pth").path)
    }
    static var python: URL {
        let packed = root.appendingPathComponent("Python/bin/python3.14")
        if FileManager.default.isExecutableFile(atPath: packed.path) { return packed }
        return root.appendingPathComponent(".venv/bin/python")
    }
}

enum Sample: String, CaseIterable {
    case short, outcome, walk, hour, example
    var url: URL {
        #if VERIFY
        if self == .example, ProcessInfo.processInfo.arguments.contains("--test-pauses") {
            return Location.root.appendingPathComponent(".build/pauses.mp4")
        }
        #endif
        return Location.root.appendingPathComponent("Models/\(rawValue).mp4")
    }
    var title: String {
        switch self {
        case .short: return "Short phrase · 1.4 s"
        case .outcome: return "Three words · 1.1 s"
        case .walk: return "Similar words · 1.6 s"
        case .hour: return "Longer phrase · 2.2 s"
        case .example: return "Difficult passage · 7.1 s"
        }
    }
}

/// The only link to the decoder is two anonymous pipes. One serial queue owns them.
final class Reader {
    private let queue = DispatchQueue(label: "app.sotto.decode", qos: .userInitiated)
    private var child: Process?
    private var writer: FileHandle?
    private var output: FileHandle?
    private let vacancy = DispatchSemaphore(value: 1)

    private func line(timeout: Int32) throws -> Reading {
        guard let output else { throw ReadIssue("Reader is offline.") }
        var response = Data()
        while response.count < 65536 {
            var state = pollfd(fd: output.fileDescriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&state, 1, timeout) > 0 else {
                throw ReadIssue("The local reader stopped responding. Restart it and try again.")
            }
            // FileHandle.read(upToCount:) can wait for the entire requested count on macOS.
            // read(2) returns immediately when the worker flushes a short JSON line.
            var bytes = [UInt8](repeating: 0, count: 4096)
            let size = Darwin.read(output.fileDescriptor, &bytes, bytes.count)
            guard size > 0 else { throw ReadIssue("Reader exited. Check the local model files.") }
            response.append(contentsOf: bytes.prefix(size))
            if bytes[size - 1] == 10 { return try JSONDecoder().decode(Reading.self, from: response) }
        }
        throw ReadIssue("Invalid response from the reader.")
    }

    func startSync() throws -> Reading {
        stopSync()
        let root = Location.root
        let task = Process()
        let pipeIn = Pipe(), pipeOut = Pipe()
        task.executableURL = Location.python
        task.currentDirectoryURL = root
        task.arguments = ["-I", "-B", root.appendingPathComponent("Engine/reader.py").path]
        if !Location.bundledModels {
            task.arguments?.append(ModelStore.directory.path)
        }
        task.standardInput = pipeIn
        task.standardOutput = pipeOut
        task.standardError = FileHandle.standardError
        try task.run()
        child = task
        writer = pipeIn.fileHandleForWriting
        output = pipeOut.fileHandleForReading
        return try line(timeout: 90000)
    }

    func readSync(_ data: Data, final: Bool) throws -> Reading {
        guard let writer, child?.isRunning == true else { throw ReadIssue("Local reader disconnected.") }
        var count = UInt32(data.count / Timeline.bytes).bigEndian
        try writer.write(contentsOf: Data([final ? 1 : 0]) + withUnsafeBytes(of: &count) { Data($0) })
        try writer.write(contentsOf: data)
        return try line(timeout: 30000)
    }

    func stopSync() {
        try? writer?.close()
        if let child, child.isRunning { child.terminate() }
        writer = nil
        output = nil
        child = nil
    }

    typealias Callback = (Result<Reading, Error>) -> Void
    func start(_ callback: @escaping Callback) {
        queue.async {
            let result = Result { try self.startSync() }
            DispatchQueue.main.async { callback(result) }
        }
    }

    func decode(_ data: Data, final: Bool, _ callback: @escaping Callback) {
        // Out-of-date previews are disposable. A final result always takes priority.
        if !final && vacancy.wait(timeout: .now()) == .timedOut { return }
        queue.async {
            let result = Result { try self.readSync(data, final: final) }
            if !final { self.vacancy.signal() }
            DispatchQueue.main.async { callback(result) }
        }
    }

    func afterDecoding(_ callback: @escaping () -> Void) {
        queue.async { DispatchQueue.main.async { callback() } }
    }

    func personalize(_ clips: [Phrase], corrections: Bool = false, _ callback: @escaping Callback) {
        queue.async {
            let result = Result { () throws -> Reading in
                guard let handle = self.writer, self.child?.isRunning == true else {
                    throw ReadIssue("Reader disconnected.")
                }
                func send(_ n: Int) throws {
                    var value = UInt32(n).bigEndian
                    try handle.write(contentsOf: withUnsafeBytes(of: &value) { Data($0) })
                }
                guard (corrections ? clips.count == 6 : (clips.isEmpty || clips.count == 10)),
                      clips.allSatisfy({ (1...180).contains($0.text.utf8.count) &&
                          $0.pixels.count % Timeline.bytes == 0 &&
                          (12...175).contains($0.pixels.count / Timeline.bytes) }) else {
                    throw ReadIssue("Invalid training batch.")
                }
                try handle.write(contentsOf: Data([corrections ? 4 : (clips.isEmpty ? 3 : 2)]))
                try send(clips.count)
                for clip in clips {
                    let text = Data(clip.text.utf8)
                    try send(clip.pixels.count / Timeline.bytes)
                    try send(text.count)
                    try handle.write(contentsOf: text)
                    try handle.write(contentsOf: clip.pixels)
                }
                return try self.line(timeout: 360000)
            }
            DispatchQueue.main.async { callback(result) }
        }
    }
}
