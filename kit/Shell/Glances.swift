import WidgetKit

/// Hands the app's widgets what its page says is worth a glance. An app with widgets lists it in `AppFeatures.all`.
///
///     {pictures: {"rest-awake": "data:image/jpeg;base64,…"}}   each is kept until another comes by the same name, or null
///     {glance: {…}}                                            the facts, as that app's widgets read them. Sent after their pictures
///     {glance: null}                                           signed out, or nothing to show: facts and pictures all go
///
/// Pictures take a page some work, so it only makes them where they'd be used: an app with this in it says `Glance/1` in its user agent.
@MainActor final class Glances: Feature {
    func hear(_ message: [String: Any]) {
        guard let folder = Glance.folder, message["glance"] != nil || message["pictures"] != nil else { return }
        let files = FileManager.default
        var changed = false
        func keep(_ data: Data?, as name: String) {
            let file = folder.appending(path: name)
            guard data != (try? Data(contentsOf: file)) else { return }
            changed = true
            if let data { try? data.write(to: file, options: .atomic) } else { try? files.removeItem(at: file) }
        }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, said) in message["pictures"] as? [String: Any] ?? [:] where Glance.isName(name) {
            guard let said = said as? String else { keep(nil, as: name); continue }
            guard said.hasPrefix("data:image/"), let comma = said.firstIndex(of: ","), let data = Data(base64Encoded: String(said[said.index(after: comma)...])), data.count < 2_000_000 else { continue }
            keep(data, as: name)
        }
        if let facts = message["glance"] as? [String: Any], JSONSerialization.isValidJSONObject(facts) {
            // Sorted, so the same facts said twice are the same file, and nothing is drawn again for them.
            keep(try? JSONSerialization.data(withJSONObject: facts, options: .sortedKeys), as: Glance.facts)
        } else if message["glance"] is NSNull {
            for name in (try? files.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? [] { keep(nil, as: name) }
        }
        if changed { WidgetCenter.shared.reloadAllTimelines() }
    }
}
