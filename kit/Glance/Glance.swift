import SwiftUI
import UIKit

/// What an app's page last told its widgets: a few facts, and the pictures that go with them (kit/Shell/Glances.swift puts them here).
/// They're in the folder the app and its widgets share, an App Group: `group.` and the app's bundle id, in the entitlements of both.
/// A widget opens no page and asks no site, so what isn't here can't be on it.
enum Glance {
    static let folder: URL? = {
        var id = Bundle.main.bundleIdentifier ?? ""
        if id.hasSuffix(".widgets") { id.removeLast(".widgets".count) }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group." + id)?.appending(path: "glance", directoryHint: .isDirectory)
    }()
    static let facts = "facts.json"

    /// The facts, as this app's widgets read them. Nil until the page has said any, or once it has taken them back.
    static func read<Facts: Decodable>(_ kind: Facts.Type = Facts.self) -> Facts? {
        folder.flatMap { try? Data(contentsOf: $0.appending(path: facts)) }.flatMap { try? JSONDecoder().decode(kind, from: $0) }
    }
    static func picture(_ name: String) -> Image? {
        folder.flatMap { try? Data(contentsOf: $0.appending(path: name)) }.flatMap(UIImage.init(data:)).map { Image(uiImage: $0) }
    }
    /// A picture's name is a page's word, and it becomes a file's.
    static func isName(_ name: String) -> Bool { name != facts && name.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,63}/) != nil }
}

extension Color {
    /// "#3dff3d"
    init(hex: String) {
        let n = Int(hex.dropFirst(), radix: 16) ?? 0xffffff
        self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}
