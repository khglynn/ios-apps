#if DEBUG
import UIKit
import WebKit

/// What Lift's page is to say for the widgets (site/public/glance.js in khglynn/wkt), for the Simulator check, until the live site has
/// that file. Then this can go. Only a debug build has it, and only when the check asks (LIFT_MADE_UP).
@MainActor final class MadeUp: Feature {
    func hear(_ message: [String: Any]) {}
    func opened(_ web: WKWebView) {
        guard ProcessInfo.processInfo.environment["LIFT_MADE_UP"] != nil else { return }
        // Asked of the page once it's up. Put in it to run as it loads, this never ran on GitHub's Macs after Lift's page changed on
        // December 28, 2026, and nothing said why. What goes wrong now is written over the page, for the check's picture.
        Task {
            while (try? await web.evaluateJavaScript("!!(window.LIFT && LIFT.beast && LIFT.world && window.DATA && DATA.worlds)")) as? Bool != true { try? await Task.sleep(for: .seconds(1)) }
            do { _ = try await web.evaluateJavaScript(Self.said + "\n0") }
            catch {
                let words = UILabel(frame: CGRect(x: 8, y: 60, width: 380, height: 200))
                words.text = "\((error as NSError).userInfo)"
                words.numberOfLines = 0
                words.backgroundColor = .white
                web.addSubview(words)
            }
        }
    }

    /// The pictures are the live site's own engine printing one of its own posters and its own alligator, whose back and arms are said to be
    /// tired. The button is how the check knows it's all been said, and until then it says how far it got.
    private static let said = #"""
    (async () => {
      const said = document.createElement('button'); said.style.cssText = 'position:fixed;left:8px;top:60px;z-index:99999;background:#fff;color:#000'; document.body.append(said);
      const at = (words) => { said.textContent = words; }; at('Waiting for the page'); addEventListener('unhandledrejection', (e) => at(said.textContent + ': ' + e.reason));
      const send = (x) => webkit.messageHandlers.kevinhg.postMessage(x), wait = (ms) => new Promise((go) => setTimeout(go, ms));
      await wait(6000);
      const { world: W, press: P, beast: B, next: N } = LIFT, slug = 'push-pull-legs', { light, dark } = DATA.worlds[slug].inks, k = 3, card = Math.round(innerWidth - 24);
      at('Fetching the poster'); await W.set(slug); await wait(3000);
      /** The poster `across` CSS px wide, from `down` of the way to its foot, cut to w by h. */
      const cut = async (w, h, across, down, more) => { const tall = h * k * 1.06, zoom = (across * k * DATA.worlds[slug].tall) / tall; while (P.moving) await wait(100);
        return P.shoot(w * k, h * k, 1, () => W.pose({ awake: 1, rod: 0, melt: 0, let: 0, level: 0, dim: 0, film: 1, words: 0, rows: 0, past: 0, flood: 1e5, crest: 0, zoom, shift: down * tall * zoom - .3 * tall * (zoom - 1), ...more }), { name: 'world', ink: DATA.worlds[slug].inks }).toDataURL('image/jpeg', .86); };
      const animal = async () => { const rested = N.rested, inks = B.all()[B.who].inks, tired = { back: .95, biceps: .8, quads: .3, glutes: .5, hamstrings: .4 };
        N.rested = () => { const now = rested(); for (const [part, cook] of Object.entries(tired)) now[part] = { ...now[part], cook }; return now; };
        const src = await B.print(inks), img = new Image(), out = Object.assign(document.createElement('canvas'), { width: 236 * k, height: 170 * k }); N.rested = rested;
        await new Promise((done, failed) => Object.assign(img, { onload: done, onerror: failed, src })); out.getContext('2d').drawImage(img, 0, 0, img.width, img.width * 170 / 236, 0, 0, out.width, out.height); return out.toDataURL('image/jpeg', .86); };
      at('Printing the poster'); const resting = { 'rest-asleep': await cut(card, 160, card, .13, { awake: 0 }), 'rest-awake': await cut(card, 160, card, .13, { awake: 1 }), 'rest-eye': await cut(40, 29, 62, .045, { awake: 1 }) };
      at('Printing the alligator'); const wide = await Promise.race([animal(), wait(60000)]).catch(() => null);
      at('Printing the square'); const pictures = { ...resting, 'next-wide': wide || await cut(236, 170, 236, .03, { awake: 1 }), 'next-square': await cut(170, 170, 170, .03, { awake: 1, let: 1, crest: 1, crestY: 170 * k * .57, crestH: 170 * k * .42 }) };
      const now = Date.now();
      send({ pictures });
      send({ glance: { next: [{ from: 0, title: 'Push', line: 'Day 1 of 5 · 37 min', why: 'Chest, shoulders and triceps are rested', brief: 'You’re rested for it', ...B.all()[B.who].inks, art: slug }] } });
      send({ rest: { day: 'Push', name: 'Cable Fly Crossovers', line: 'Set 2 of 3, 30 lb × 12', from: now, until: now + 110000, up: false, light, dark, art: slug } });
      at('All said');
    })();
    """#
}
#endif
