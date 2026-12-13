import Foundation

@main
struct ModelDownload {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1])
        let ok = try await ModelStore.prepare(at:root,download:true) { print($0) }
        let offline = try await ModelStore.prepare(at:root,download:false) { _ in fatalError("Unexpected network") }
        precondition(ok && offline)
        print("All downloads and offline verification passed.")
    }
}
