import Foundation

// Run: swiftc -parse-as-library Sources/Engine/DownloadEngine.swift Sources/Engine/SegmentWorker.swift Sources/Engine/FileStorageManager.swift Tests/FilenameResolutionTests.swift -o /tmp/idmac_filename_tests && /tmp/idmac_filename_tests

private func check(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct FilenameResolutionTests {
    static func main() async {
        let uptvURL = URL(string: "https://cdn.uptvs.com/?s=11&f=serial/Person_of_Interest/S3/Person_of_Interest_S03_E04_1080p_UPTV.co.mp4")!
        let redirectedURL = URL(string: "https://tca131-2.pishtazmovie.ir/prei2saff/uptv/dl1/uptv/serial/Person_of_Interest/S3/Person_of_Interest_S03_E04_1080p_UPTV.co.mp4")!

        // 1. Redirected URL path used when Content-Disposition has no filename
        let r1 = DownloadEngine.resolveFilename(from: uptvURL, responseURL: redirectedURL, contentDisposition: "attachment")
        check(r1 == "Person_of_Interest_S03_E04_1080p_UPTV.co.mp4", "redirected URL: got \(r1)")

        // 2. Query parameter fallback when probe fails / no redirect
        let r2 = DownloadEngine.resolveFilename(from: uptvURL)
        check(r2 == "Person_of_Interest_S03_E04_1080p_UPTV.co.mp4", "query fallback: got \(r2)")

        // 3. Content-Disposition filename with apostrophe inside quotes
        let r3 = DownloadEngine.resolveFilename(
            from: URL(string: "https://example.com/")!,
            contentDisposition: "attachment; filename=\"Schindler's List.mp4\""
        )
        check(r3 == "Schindler's List.mp4", "quoted apostrophe: got \(r3)")

        // 4. Content-Disposition RFC 5987 filename* takes precedence and decodes UTF-8
        let r4 = DownloadEngine.resolveFilename(
            from: URL(string: "https://example.com/id/123")!,
            contentDisposition: "attachment; filename=\"fallback.mp4\"; filename*=UTF-8''My%20Movie%20%282026%29.mp4"
        )
        check(r4 == "My Movie (2026).mp4", "RFC 5987 filename*: got \(r4)")

        // 5. Path traversal stripped from Content-Disposition
        let r5 = DownloadEngine.resolveFilename(
            from: URL(string: "https://example.com/")!,
            contentDisposition: "attachment; filename=\"../../etc/passwd\""
        )
        check(r5 == "passwd", "path traversal: got \(r5)")

        // 6. Invalid filename ("..") falls back to timestamp instead of escaping
        let r6 = DownloadEngine.resolveFilename(
            from: URL(string: "https://example.com/?s=11&v=1.2.3&next=https://other.com")!,
            contentDisposition: "attachment; filename=\"..\""
        )
        check(r6.hasPrefix("download_"), "timestamp fallback: got \(r6)")

        // 7. Standard URL path
        let r7 = DownloadEngine.resolveFilename(from: URL(string: "https://example.com/files/archive.zip")!)
        check(r7 == "archive.zip", "standard path: got \(r7)")

        // 8. Optional live probe check when RUN_LIVE_PROBE=1
        if ProcessInfo.processInfo.environment["RUN_LIVE_PROBE"] == "1" {
            do {
                let probe = try await DownloadEngine.probe(url: uptvURL)
                check(probe.filename == "Person_of_Interest_S03_E04_1080p_UPTV.co.mp4", "live probe filename: got \(probe.filename)")
                check(probe.totalSize > 0, "live probe size: got \(probe.totalSize)")
                check(probe.supportsResume, "live probe resume: expected true")
                print("LIVE PROBE PASS: \(probe.filename) (\(probe.totalSize) bytes, resume=\(probe.supportsResume))")
            } catch {
                fputs("FAIL: live probe threw \(error)\n", stderr)
                exit(1)
            }
        }

        print("ALL FILENAME RESOLUTION TESTS PASSED")
    }
}
