#if DEBUG
import WebKit

/// Made-up answers for the Simulator check, so it spends nothing and always gets the same thing. Only a debug build has this, and
/// only when the check asks for it (KHG_MADE_UP): nothing of it is in a build anyone installs.
///
/// It stands in for the one address the page asks (app/api/iphone in khglynn/eachie), inside the page itself.
@MainActor final class MadeUp: Feature {
    func hear(_ message: [String: Any]) {}
    func opened(_ web: WKWebView) {
        guard ProcessInfo.processInfo.environment["KHG_MADE_UP"] != nil else { return }
        web.configuration.userContentController.addUserScript(WKUserScript(source: Self.answers, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
    /// What the server would say of a round the next time it's asked: one more has answered, and after the last, who agrees.
    static func next(_ round: Round) -> Round {
        var next = round
        if let at = [3, 0, 5, 7, 1, 6, 4, 2].first(where: { $0 < round.who.count && round.who[$0] == "wait" }) { next.who[at] = "in"; return next }
        let responses: [[String: Any]] = zip(names, round.who).map { ["modelId": $0[0] + "/made-up", "success": $1 == "in"] }
        let synthesis = round.question.contains("houseplants") ? #"""
        TL;DR: Not so you’d notice. An open window does far more.

        SPLIT: {"agree": ["Claude", "GPT", "Gemini", "Grok", "DeepSeek", "Mistral", "Qwen", "Muse"], "differ": []}
        """# : #"""
        TL;DR: A little dish soap is fine.

        SPLIT: {"agree": ["Claude", "GPT", "Gemini", "Mistral", "Qwen", "Muse"], "differ": ["Grok", "DeepSeek"]}
        """#
        return round.after(["finished": true, "result": ["responses": responses, "synthesis": synthesis] as [String: Any]], makers: names)
    }
    private static let names = [["anthropic", "Claude"], ["openai", "GPT"], ["google", "Gemini"], ["x-ai", "Grok"], ["deepseek", "DeepSeek"], ["mistralai", "Mistral"], ["qwen", "Qwen"], ["meta", "Muse"]]

    private static let answers = #"""
    (() => {
      const real = window.fetch, pause = (ms) => new Promise((go) => setTimeout(go, ms)), runs = new Map();
      const MODELS = [['anthropic', 'Claude', 'Claude Haiku 5.5'], ['openai', 'GPT', 'GPT-6 Luna'], ['google', 'Gemini', 'Gemini 3.5 Flash Lite'], ['x-ai', 'Grok', 'Grok 4.3'], ['deepseek', 'DeepSeek', 'DeepSeek V4.1 Flash'], ['mistralai', 'Mistral', 'Mistral 5 Flash'], ['qwen', 'Qwen', 'Qwen4 35B'], ['meta', 'Muse', 'Muse Glimmer 1.5']];
      const FINE = 'A **small amount of dish soap is fine** on a pan that’s well seasoned.\n\n- Seasoning is oil that has baked into a hard layer. Mild soap doesn’t dissolve it.\n- What does harm: soaking, the dishwasher, and putting it away wet.';
      const WAIT = 'On a **new pan**, skip soap until it has had a few rounds of oil and heat. After that a little does no harm.';
      const COMBINED = 'TL;DR: A little dish soap is fine. What ruins the pan is soaking it, or putting it away wet.\n\nThe rule is left over from **lye soap**, which strips seasoning. Today’s dish soaps are too mild to dissolve oil that has baked on.\n\n- Wash it soon after cooking, with a drop of soap if you like.\n- Dry it on the stove for a minute, then wipe on a thin film of oil.';
      const differs = (query) => (query.includes('houseplants') ? [] : ['Grok', 'DeepSeek']);
      const make = (query) => {
        const differ = differs(query);
        const responses = MODELS.map(([slug, name, model]) => ({ modelId: slug + '/made-up', model: 'Maker: ' + model, success: true, content: differ.includes(name) ? WAIT : FINE, summary: differ.includes(name) ? '- Skip soap until a new pan is seasoned\n- Hot water and a stiff brush are enough' : '- Blames lye soap for the old rule\n- Soaking does the damage, not soap' }));
        const agree = MODELS.map((m) => m[1]).filter((name) => !differ.includes(name));
        const synthesis = differ.length ? COMBINED : 'TL;DR: Not so you’d notice. An open window does far more.\n\nThe idea comes from tests in **sealed boxes**. A living room would need hundreds of plants to match the air that leaks in anyway.';
        return { query, responses, title: differ.length ? 'Soap on cast iron' : 'Plants and clean air', synthesis: synthesis + '\n\nSPLIT: ' + JSON.stringify({ agree, differ, ...(differ.length ? { instead: 'Leave soap out until a new pan has had a few rounds of oil and heat.' } : {}) }), totalDurationMs: 9000, modelCount: 8, successCount: 8 };
      };
      const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
      window.fetch = async (address, how = {}) => {
        const url = new URL(address, location.href);
        if (url.host !== 'eachie.ai' || url.pathname !== '/api/iphone') return real(address, how);
        if (how.method === 'DELETE') return json({ deleted: 1 });
        if (how.method === 'GET') {
          const run = runs.get(url.searchParams.get('session'));
          return run ? json({ finished: Date.now() > run.ends, result: run.result }) : json({ error: 'That one isn’t on file.' }, 404);
        }
        // Slowly, and slower for the one they put Eachie away in the middle of, so that a slow Mac gets there before the answers do.
        const { question, sessionId } = JSON.parse(how.body), result = make(question), text = new TextEncoder();
        // What the live page is to tell the app of a round, until it does (iphone/phone.ts in khglynn/eachie). Then `tell` can go.
        const who = MODELS.map(() => 'wait'), tell = (stage) => webkit.messageHandlers.kevinhg.postMessage({ round: { id: sessionId, question, who, stage, phone: 'made-up', makers: MODELS.map((m) => m.slice(0, 2)) } });
        tell('asking');
        runs.set(sessionId, { result, ends: Date.now() + 9000 });
        return new Response(new ReadableStream({ async start(to) {
          const send = (type, data) => to.enqueue(text.encode('event: ' + type + '\ndata: ' + JSON.stringify(data) + '\n\n'));
          for (const i of [3, 0, 5, 7, 1, 6, 4, 2]) { await pause(differs(question).length ? 3000 : 5000); send('model_response', result.responses[i]); who[i] = 'in'; tell('asking'); }
          send('synthesis_start', {}); tell('weaving'); await pause(1500);
          send('complete', { result }); to.close(); tell('done');
          webkit.messageHandlers.kevinhg.postMessage({ glance: { last: { id: sessionId, question, who: MODELS.map((m) => (differs(question).includes(m[1]) ? 'no' : 'yes')), said: differs(question).length ? 'Six to two' : 'All eight agree' } } });
        } }), { headers: { 'Content-Type': 'text/event-stream' } });
      };
    })();
    """#
}
#endif
