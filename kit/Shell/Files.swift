import WebKit

/// A file the site offers (`<a download>`), handed to the phone's share sheet. It's on the phone only while that sheet is open, and
/// one left by an app that was closed too soon goes the next time it opens.
@MainActor final class Files: NSObject, WKDownloadDelegate {
    private let shelf = FileManager.default.temporaryDirectory.appendingPathComponent("handed-over", isDirectory: true)
    private weak var screen: UIViewController?
    private var files: [ObjectIdentifier: URL] = [:]

    override init() {
        super.init()
        try? FileManager.default.removeItem(at: shelf)
    }
    func take(_ download: WKDownload, over screen: UIViewController) {
        self.screen = screen
        download.delegate = self
    }

    /// Sent somewhere else for it: the sign-in ran out, and what's there is the sign-in's page, not the file.
    func download(_ download: WKDownload, willPerformHTTPRedirection response: HTTPURLResponse, newRequest next: URLRequest, decisionHandler decide: @escaping @MainActor (WKDownload.RedirectPolicy) -> Void) {
        decide(next.url.map(App.isInside) == true ? .allow : .cancel)
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String, completionHandler decide: @escaping @MainActor (URL?) -> Void) {
        let folder = shelf.appendingPathComponent(UUID().uuidString, isDirectory: true), file = folder.appendingPathComponent((name as NSString).lastPathComponent)
        guard (response as? HTTPURLResponse)?.statusCode ?? 200 < 300,
              (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])) != nil else { return decide(nil) }
        files[ObjectIdentifier(download)] = file
        decide(file)
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let file = files.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let clear = { _ = try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        guard let screen, screen.presentedViewController == nil else { return clear() }
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in clear() }
        screen.present(sheet, animated: true)
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let file = files.removeValue(forKey: ObjectIdentifier(download)) { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        guard let screen, screen.presentedViewController == nil else { return }
        let alert = UIAlertController(title: "That file didn’t come", message: "Try once more. If you’re signed out, sign in first.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        screen.present(alert, animated: true)
    }
}
