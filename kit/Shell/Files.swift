import WebKit

/// A file a page offers (`<a download>`), handed to the phone's share sheet. It's on the phone only while that sheet is open.
@MainActor final class Files: NSObject, WKDownloadDelegate {
    private weak var screen: UIViewController?
    private var places: [ObjectIdentifier: URL] = [:]

    func take(_ download: WKDownload, over screen: UIViewController) {
        self.screen = screen
        download.delegate = self
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String, completionHandler decide: @escaping @MainActor (URL?) -> Void) {
        // An answer that isn't the file: signed out, most likely. Nothing is saved under the file's name.
        guard (response as? HTTPURLResponse)?.statusCode ?? 200 < 300 else { return decide(nil) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])) != nil else { return decide(nil) }
        let place = folder.appendingPathComponent((name as NSString).lastPathComponent)
        places[ObjectIdentifier(download)] = place
        decide(place)
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let place = places.removeValue(forKey: ObjectIdentifier(download)) else { return }
        guard let screen, screen.presentedViewController == nil else { return clear(place) }
        let sheet = UIActivityViewController(activityItems: [place], applicationActivities: nil)
        sheet.completionWithItemsHandler = { [weak self] _, _, _, _ in self?.clear(place) }
        screen.present(sheet, animated: true)
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let place = places.removeValue(forKey: ObjectIdentifier(download)) { clear(place) }
        guard let screen, screen.presentedViewController == nil else { return }
        let alert = UIAlertController(title: "That file didn’t come", message: "Reload the page and try again.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        screen.present(alert, animated: true)
    }
    private func clear(_ place: URL) { try? FileManager.default.removeItem(at: place.deletingLastPathComponent()) }
}
