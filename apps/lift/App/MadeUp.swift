#if DEBUG
import WebKit

/// What Lift's page is to say for the widgets (site/public/glance.js in khglynn/wkt), for the Simulator check, until the live site has
/// that file. Then this can go. Only a debug build has it, and only when the check asks (LIFT_MADE_UP).
@MainActor final class MadeUp: Feature {
    func hear(_ message: [String: Any]) {}
    func opened(_ web: WKWebView) {
        guard ProcessInfo.processInfo.environment["LIFT_MADE_UP"] != nil else { return }
        web.configuration.userContentController.addUserScript(WKUserScript(source: Self.said, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    }

    /// The pictures are the live site's own engine printing one of its own posters. The button is how the check knows it's all been said.
    private static let said = #"""
    (async () => {
      const send = (x) => webkit.messageHandlers.kevinhg.postMessage(x), wait = (ms) => new Promise((go) => setTimeout(go, ms));
      while (!window.LIFT?.world?.strike || !window.DATA?.worlds) await wait(500);
      await wait(6000);
      const slug = 'push-pull-legs', { light, dark } = DATA.worlds[slug].inks, k = 3, card = Math.round(innerWidth - 24);
      /** The poster `across` CSS px wide, from `down` of the way to its foot, cut to w by h. */
      const cut = (w, h, across, down, more) => { const tall = h * k * 1.06, zoom = (across * k * DATA.worlds[slug].tall) / tall;
        return LIFT.world.strike(slug, { wide: w * k, tall: h * k, pose: { let: 0, zoom, shift: down * tall * zoom - .3 * tall * (zoom - 1), ...more } }); };
      const pictures = { 'rest-asleep': await cut(card, 160, card, .13, { awake: 0 }), 'rest-awake': await cut(card, 160, card, .13, { awake: 1 }), 'rest-eye': await cut(40, 29, 62, .045, { awake: 1 }),
        'next-wide': await cut(236, 170, 236, .03, { awake: 1 }), 'next-square': await cut(170, 170, 170, .03, { awake: 1, let: 1, crest: 1, crestY: 170 * k * .57, crestH: 170 * k * .42 }) };
      const now = Date.now();
      send({ pictures });
      send({ glance: { next: [{ from: 0, title: 'Push', line: 'Day 1 of 5 · 37 min', why: 'Chest, shoulders and triceps are rested', brief: 'You’re rested for it', light, dark, art: slug }] } });
      send({ rest: { day: 'Push', name: 'Cable Fly Crossovers', line: 'Set 2 of 3, 30 lb × 12', from: now, until: now + 110000, up: false, light, dark, art: slug } });
      const said = document.createElement('button'); said.textContent = 'All said'; said.style.cssText = 'position:fixed;left:8px;top:60px;z-index:99999';
      document.body.append(said);
    })();
    """#
}
#endif
