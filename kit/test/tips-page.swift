import AppKit
import WebKit

/* A page, tips.js, the door and the shop, together, in WebKit on a Mac. Run by kit/test/tips. */

@MainActor var failed = 0
@MainActor func check(_ name: String, _ ok: Bool, _ more: Any = "") {
    print("\(ok ? "PASS" : "FAIL")  \(name)\(ok || "\(more)".isEmpty ? "" : "  (\(more))")")
    if !ok { failed += 1 }
}

/// A site: a heading and a <tip-jar>. The path says what else.
final class Pages: NSObject, WKURLSchemeHandler {
    func webView(_ web: WKWebView, start task: any WKURLSchemeTask) {
        let url = task.request.url!
        let style = url.path == "/dressed" ? """
        <style>:root{--tip-ground:#2a1a16;--tip-ink:#f6e9d8;--tip-accent:#c8452b;--tip-on-accent:#fff;--tip-round:4px}body{margin:0;padding:80px 20px;background:#1c1210;color:#f6e9d8;font:17px -apple-system}
        .tip-title{font:italic 900 40px/1 "Arial Narrow";text-transform:uppercase}</style>
        """ : "<style>body{font:17px -apple-system;padding:80px 20px}</style>"
        let frames = url.path == "/framed" ? "<iframe src='/inside'></iframe><iframe src='app://elsewhere.test/inside'></iframe>" : ""
        let html = "<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content='width=device-width'>\(style)<body><h1>A site</h1>\(url.path == "/bare" ? "" : "<tip-jar></tip-jar>")\(frames)"
        // As strict as a site can be about scripts and styles that aren't its own.
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/html; charset=utf-8", "Content-Security-Policy": url.path == "/strict" ? "default-src 'none'" : "frame-src *"])!)
        task.didReceive(Data(html.utf8)); task.didFinish()
    }
    func webView(_ web: WKWebView, stop task: any WKURLSchemeTask) {}
}

@MainActor final class Screen {
    let web: WKWebView, window: NSWindow, apple = MadeUpApple(["small": ("$1.11", true), "medium": ("$2.22", true), "large": ("9,99 €", true)])
    private var door: ShopDoor?
    static let list = #"{"sheet":{"button":"Leave a monthly tip","title":"Buy Kevin a coffee","words":"I’m Kevin. I make this on my own time, and it’s free for everyone.","line":"Thank you for keeping the coffee on.","privacy":"https://site.test/privacy"},"products":[{"id":"small","kind":"monthly","name":"Small monthly tip"},{"id":"medium","kind":"monthly","name":"Medium monthly tip"},{"id":"large","kind":"monthly","name":"Large monthly tip"}]}"#

    init(browser: Bool = false, list: String? = nil) {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(Pages(), forURLScheme: "app")
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        window = NSWindow(contentRect: web.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = web
        apple.time = Date(timeIntervalSince1970: 1_798_200_000)                   // December 25, 2026
        guard !browser else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tips-\(UUID().uuidString)/shop.json")
        let shop = Shop(products: Data((list ?? Self.list).utf8), till: apple, file: file, now: { [apple] in apple.time })!
        let door = ShopDoor(shop, home: URL(string: "app://site.test/")!, script: try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8))
        // As an app not on this kit does it: the view is there already, and no page has opened.
        door.dress(web.configuration.userContentController)
        web.configuration.userContentController.add(door, name: "kevinhg")
        door.start()
        self.door = door
    }
    func open(_ address: String) async {
        web.load(URLRequest(url: URL(string: address)!))
        repeat { try? await Task.sleep(for: .milliseconds(30)) } while web.isLoading
    }
    /// Runs in the page, as the site's own script would.
    @discardableResult func run(_ body: String) async -> Any? {
        do { return try await web.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) } catch { return "threw: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)" }
    }
    func text(_ of: String) async -> String { await run("return document.querySelector('\(of)')?.innerText ?? 'nothing'") as? String ?? "?" }
    /// Until something in the page is true, or two seconds.
    func until(_ this: String) async -> Bool {
        for _ in 0..<60 { if await run("return !!(\(this))") as? Bool == true { return true }; try? await Task.sleep(for: .milliseconds(33)) }
        return false
    }
    func tap(_ what: String) async { await run("document.querySelector('\(what)').click()") }
    func openSheet() async -> Bool { guard await until("document.querySelector('tip-jar .tip-open')") else { return false }; await tap("tip-jar .tip-open"); return await until("document.querySelector('dialog.tip-sheet')?.matches(':modal')") }
    func idle() async { _ = await until("!document.querySelector('.tip-sheet').hasAttribute('data-busy')") }
    func picture(_ name: String) async {
        let folder = CommandLine.arguments[2]
        guard !folder.isEmpty, let shot = try? await web.takeSnapshot(configuration: nil), let tiff = shot.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }
}

@main struct Run {
    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)        // no icon, no window: it draws where nobody sees it
        Task { @MainActor in
            await tipping(); await dark(); await off(); await hostile(); await elsewhere()
            print(failed == 0 ? "tips: every check passed" : "tips: \(failed) failed"); exit(failed == 0 ? 0 : 1)
        }
        NSApplication.shared.run()
    }

    @MainActor static func tipping() async {
        let s = Screen(); await s.open("app://site.test/dressed")
        check("the tag becomes a button, in the app's own words", await s.until("document.querySelector('tip-jar').innerText === 'Leave a monthly tip'"), await s.text("tip-jar"))
        await s.picture("1 the tag")
        check("it opens the sheet over the page", await s.openSheet())
        _ = await s.until("document.querySelector('.tip-sheet').innerText.includes('$1.11')")
        let all = await s.text(".tip-sheet")
        check("each amount has its name, its price as Apple gives it, and how often", ["$1.11 a month", "$2.22 a month", "9,99 € a month"].allSatisfy(all.contains) && all.contains("Apple's name"), all)
        check("beside them: it renews until they stop it, and how to stop", all.contains("every month until you stop it") && all.contains("Stop any time, here or in Settings, at least a day before it renews."))
        check("and what they get", all.contains("While it’s on, the app shows a thank-you line with the month you started. It doesn’t unlock anything else."))
        check("with the terms and the privacy policy", await s.run("return [...document.querySelectorAll('.tip-links a')].map((a) => a.textContent + ' ' + a.href).join()") as? String == "Terms of Use https://www.apple.com/legal/internet-services/itunes/dev/stdeula/,Privacy Policy https://site.test/privacy")
        check("and restore", all.contains("Restore purchases"))
        check("every button is big enough for a thumb", await s.run("return [...document.querySelectorAll('.tip-sheet button')].filter((b) => b.offsetParent && b.offsetHeight < 44).map((b) => b.className).join()") as? String == "")
        await s.picture("2 the sheet")

        s.apple.next = [.close]; await s.tap("[data-id=small]"); await s.idle()
        check("they close Apple's sheet: nothing's said", await s.text(".tip-said") == "" && s.apple.sheets == ["small"])
        s.apple.next = [.hold]; await s.tap("[data-id=medium]"); await s.apple.sheetIsUp()
        check("while Apple's sheet is up nothing else can be pressed", await s.run("return [...document.querySelectorAll('.tip-amount, .tip-restore')].every((b) => b.disabled)") as? Bool == true)
        await s.run("document.querySelectorAll('.tip-amount').forEach((b) => { b.disabled = false; b.click(); })")
        s.apple.letGo(); await s.idle()
        check("nor by a page that presses it anyway", s.apple.sheets == ["small", "medium"], s.apple.sheets)
        s.apple.next = [.wait]; s.apple.time += 61; await s.tap("[data-id=small]"); await s.idle()
        check("a parent has to say yes first", await s.text(".tip-said") == "It needs a yes from someone else first. It shows up here by itself once that’s done.")

        await s.tap("[data-id=small]"); let on = await s.until("document.querySelector('.tip-said').innerText === 'Thank you. It’s on from today.'")
        check("a tip: thank you", on, await s.text(".tip-said"))
        let going = await s.text(".tip-sheet")
        check("the amounts give way to what's on, and when it renews", going.contains("Thank you for keeping the coffee on. Since December 2026.") && going.contains("$1.11 a month. It renews January 24, 2027.") && !going.contains("$2.22"), going)
        await s.picture("3 it's on")
        check("the page behind says thank you too", await s.text("tip-jar .tip-line") == "Thank you for keeping the coffee on. Since December 2026.", await s.text("tip-jar"))

        await s.tap(".tip-manage"); await s.idle()
        check("change or stop is Apple's own sheet", s.apple.sheets.last == "manage")
        await s.apple.change(renews: true, next: "large")
        let larger = await s.until("document.querySelector('.tip-status').innerText.includes('From January 24, 2027 it’s')")
        check("another amount from next month", larger, await s.text(".tip-status"))
        await s.apple.change(renews: false); let stopped = await s.until("document.querySelector('.tip-status').innerText.includes('You’ve stopped it, so it ends January 24, 2027 and you won’t be charged again.')")
        check("stopped: it says when it ends, and that's the last of it", stopped, await s.text(".tip-status"))
        await s.tap(".tip-restore"); let found = await s.until("document.querySelector('.tip-said').innerText === 'Found it. Your monthly tip is on.'")
        check("restore says how it went", found, await s.text(".tip-said"))
        await s.tap(".tip-close")
        check("closing leaves nothing behind", await s.until("!document.querySelector('.tip-sheet')"))
        s.apple.time += 31 * 86_400; await s.run("Object.defineProperty(document, 'hidden', { value: false }); document.dispatchEvent(new Event('visibilitychange'))")
        check("a month on, back in the app: it's over, and the button is back", await s.until("document.querySelector('tip-jar').innerText === 'Leave a monthly tip'"), await s.text("tip-jar"))
        await s.run("document.querySelector('tip-jar').remove(); document.body.append(document.createElement('tip-jar'), document.createElement('tip-jar'))")
        check("a page that draws itself again, or has two, gets it in each", await s.until("[...document.querySelectorAll('tip-jar')].filter((j) => j.innerText === 'Leave a monthly tip').length === 2"))
    }

    @MainActor static func dark() async {
        let s = Screen(); s.apple.signal = false; await s.open("app://site.test/"); try? await Task.sleep(for: .milliseconds(200))
        check("no signal: no button that goes nowhere", await s.text("tip-jar") == "")
        s.apple.signal = true; await s.run("dispatchEvent(new Event('online'))")
        let opened = await s.openSheet()
        check("signal comes back: there it is", opened)
        await s.picture("4 no CSS at all")
        await s.tap(".tip-restore"); let none = await s.until("document.querySelector('.tip-said').innerText === 'There’s no monthly tip on this Apple Account.'")
        check("nothing to restore: it says so", none, await s.text(".tip-said"))
        s.apple.time += 61; s.apple.next = [.throwing(.signal)]; await s.tap("[data-id=small]"); await s.idle()
        check("the signal goes in the middle: it doesn't claim to know", await s.text(".tip-said") == "Couldn’t reach Apple. If a payment did go through, it shows up here by itself.", await s.text(".tip-said"))
        let t = Screen(); await t.open("app://site.test/strict")
        let strict = await t.openSheet(), wide = await t.run("return getComputedStyle(document.querySelector('.tip-amount')).display") as? String
        check("a site with the strictest content policy still gets it, tidy", strict && wide == "flex", wide ?? "")
    }

    @MainActor static func off() async {
        let s = Screen(); s.apple.open = false; await s.open("app://site.test/"); try? await Task.sleep(for: .milliseconds(200))
        check("purchases turned off on the phone: nothing's offered", await s.text("tip-jar") == "")
        let u = Screen(); u.apple.shelf = [:]; await u.open("app://site.test/"); try? await Task.sleep(for: .milliseconds(200))
        check("nothing set up at Apple yet: nothing's offered", await u.text("tip-jar") == "")
        let b = Screen(browser: true); await b.open("app://site.test/"); try? await Task.sleep(for: .milliseconds(200))
        check("in a browser the tag is empty and takes no room", await b.run("const j = document.querySelector('tip-jar'); return j.innerHTML + j.getBoundingClientRect().height") as? String == "0")
        let n = Screen(); await n.open("app://site.test/bare"); try? await Task.sleep(for: .milliseconds(200))
        check("a page without the tag gets nothing", await n.run("return document.querySelectorAll('tip-jar, .tip-sheet, .tip-open').length") as? Int == 0)
    }

    @MainActor static func hostile() async {
        let rude = Screen.list.replacingOccurrences(of: "Buy Kevin a coffee", with: "<img src=x onerror='window.got=1'>").replacingOccurrences(of: "I’m Kevin.", with: "<script>window.got=1</script>")
        let s = Screen(list: rude); s.apple.shelf = ["small": ("<b onclick=1>$1</b>", true)]; await s.open("app://site.test/framed")
        _ = await s.openSheet(); try? await Task.sleep(for: .milliseconds(200))
        check("names, prices and words are only ever words", await s.run("return !window.got && !document.querySelector('.tip-sheet img, .tip-sheet b, .tip-sheet script') && document.querySelector('.tip-price').textContent.startsWith('<b')") as? Bool == true)
        let frames = await s.run("let sent = 0; for (const f of document.querySelectorAll('iframe')) { try { f.contentWindow.webkit.messageHandlers.kevinhg.postMessage({ shop: { do: 'buy', id: 'small', ask: 1 } }); sent++ } catch {} } await new Promise((r) => setTimeout(r, 300)); return sent") as? Int
        check("a frame inside the page can't buy", frames == 1 && s.apple.sheets.isEmpty, "\(frames ?? -1) sent, \(s.apple.sheets)")
        for nonsense in ["1", "'buy'", "[]", "{ shop: 1 }", "{ shop: 'buy' }", "{ shop: { do: 'buy' } }", "{ shop: { do: 'buy', id: { a: 1 }, ask: 1.5 } }", "{ shop: [1] }", "null", "{ shop: { do: 'grant', id: 'small' } }"] { await s.run("webkit.messageHandlers.kevinhg.postMessage(\(nonsense))") }
        try? await Task.sleep(for: .milliseconds(200))
        check("messages that make no sense do nothing", s.apple.sheets.isEmpty && s.apple.made.isEmpty)
        check("a request this app doesn't know gets a no, not silence", await s.run("return await new Promise((r) => { addEventListener('kevinhg:shop', (e) => e.detail.ask === 5 && r(e.detail.answer + ' ' + e.detail.why)); webkit.messageHandlers.kevinhg.postMessage({ shop: { do: 'rent', ask: 5 } }) })") as? String == "refused unknown")
        await s.run("dispatchEvent(new CustomEvent('kevinhg:shop', { detail: { did: 'news', answer: 'came', items: [], sheet: {}, monthly: { id: 'small', since: 0, until: 9e15 } } }))")
        check("a page can fool itself, but nothing was sold", s.apple.made.isEmpty)
        await s.open("app://elsewhere.test/")
        await s.run("window.heard = 0; addEventListener('kevinhg:shop', () => heard++); webkit.messageHandlers.kevinhg.postMessage({ shop: { do: 'buy', id: 'small', ask: 1 } }); webkit.messageHandlers.kevinhg.postMessage({ shop: { do: 'look', ask: 2 } })")
        await s.apple.elsewhere("small"); try? await Task.sleep(for: .milliseconds(300))
        let heard = await s.run("return heard") as? Int
        check("another site in the same view can't buy, and is told nothing", heard == 0 && s.apple.sheets.isEmpty)
    }

    @MainActor static func elsewhere() async {
        let s = Screen(); await s.open("app://site.test/"); _ = await s.openSheet()
        await s.apple.elsewhere("medium"); let came = await s.until("document.querySelector('.tip-said').innerText === 'Your tip came through. Thank you.' && document.querySelector('tip-jar .tip-line')")
        check("a tip that comes through later: the open sheet and the page both show it", came, await s.text(".tip-sheet"))
        await s.apple.refund(0); let gone = await s.until("document.querySelector('.tip-said').innerText === 'Your tip was refunded, and it’s stopped.' && !document.querySelector('tip-jar .tip-line')")
        check("a refund, the same", gone, await s.text(".tip-sheet"))
        await s.tap(".tip-close"); await s.apple.elsewhere("small"); _ = await s.until("document.querySelector('tip-jar .tip-line')")
        await s.apple.refund(1); _ = await s.until("!document.querySelector('tip-jar .tip-line')"); _ = await s.openSheet()
        check("one that came with no sheet up is said on the next sheet", await s.text(".tip-said") == "Your tip was refunded, and it’s stopped.", await s.text(".tip-sheet"))
        await s.tap(".tip-close"); _ = await s.until("!document.querySelector('.tip-sheet')"); _ = await s.openSheet()
        check("and only once", await s.text(".tip-said") == "")
        await s.tap(".tip-close"); await s.apple.elsewhere("small"); s.web.reload()
        repeat { try? await Task.sleep(for: .milliseconds(30)) } while s.web.isLoading
        check("the page opens again: the thank-you line is there from the start", await s.until("document.querySelector('tip-jar .tip-line')"))
    }
}
