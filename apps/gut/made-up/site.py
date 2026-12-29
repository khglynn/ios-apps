"""A made-up site at Gut's own address, for the Simulator: site.py <folder>. Nobody can sign in to the real one from here, and
nothing of Kevin's belongs in a check, so this one asks the app for the same things the same way:

  - the door: a page load without the cookie is sent to a sign-in on cloudflareaccess.com, anything else gets a 401. An address and
    a code there lead back to /cdn-cgi/access/authorized, which sets the cookie (Secure, HttpOnly, 30 days) and opens the site.
  - the page: only its own files may run; it listens with the browser's speech recognition, started inside the tap; it takes
    photos with a file field, shrinks them on a canvas and sends them; it offers a file with <a download>.

It makes its own certificate each time and leaves ca.pem and hosts in the folder. Written against the real door's answers as they
were on December 25, 2026."""
import http.server, json, pathlib, secrets, socket, ssl, subprocess, sys, urllib.parse

SITE, DOOR = "gut.kevinhg.com", "made-up.cloudflareaccess.com"
folder = pathlib.Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)
signed_in, begun = set(), set()

HEAD = '<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1%s"><meta name="color-scheme" content="light dark"><title>Made up</title>'
DOOR_PAGE = HEAD % "" + '<style>body{font:17px -apple-system;margin:20px}input,button{font:inherit;padding:12px;margin:8px 0;display:block}</style><h1>A made-up door</h1>%s'
ASK = '<p><a href="https://accounts.google.com/o/oauth2/auth">Google</a></p><form method="post" action="/cdn-cgi/access/verify-code"><input type="email" name="email" aria-label="Email" required><button>Send login code</button></form>'
CODE = '<form method="post" action="/cdn-cgi/access/callback"><input name="code" inputmode="numeric" autocomplete="one-time-code" aria-label="Code" required><button>Sign in</button></form>'
PAGE = HEAD % ", viewport-fit=cover" + '''<link rel="stylesheet" href="/page.css"><script type="module" src="/page.js"></script>
<h1>A made-up page</h1><p id="in"></p><p id="before"></p>
<button id="talk">Talk</button><p id="heard">Not listening</p>
<label>Add photos<input id="photo" type="file" accept="image/*" multiple></label><p id="got">No photo</p>
<p><a href="/api/list.csv" download>Take the list</a></p>
<button id="end">End the sign-in</button><p id="out"></p><button id="reload">Reload</button>'''
CSS = "body{margin:0;padding:calc(env(safe-area-inset-top) + 16px) 20px;font:17px/1.4 -apple-system}button,label,a{display:block;min-height:44px;padding:10px 14px;margin:6px 0;font:inherit;border:1.5px solid;border-radius:12px;box-sizing:border-box}p{margin:4px 0}"
JS = '''const at = (id) => document.getElementById(id);
const me = await fetch("/api/me");
at("in").textContent = me.ok ? "Signed in" : `Refused ${me.status}`;
at("before").textContent = localStorage.getItem("been") ? "This phone was here before" : "First time here";
localStorage.setItem("been", "yes");

// What Gut's page says for the widgets (apps/gut/Widgets/Left.swift). Who's on them is made up as well: a dot with two eyes.
if (/ Glance\\/1/.test(navigator.userAgent)) {
  const dot = (ink) => {
    const canvas = Object.assign(document.createElement("canvas"), { width: 300, height: 300 }), g = canvas.getContext("2d");
    const round = (x, y, r, fill) => { g.fillStyle = fill; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); };
    round(150, 150, 78, ink);
    for (const x of [130, 185]) { round(x, 135, 16, "#fff"); round(x + 4, 137, 8, "#1b1524"); }
    return canvas.toDataURL("image/png");
  };
  const day = { lead: { n: "350", words: "cal left", at: 0.79 }, macros: [{ n: "33", word: "protein", at: 0.8 }, { n: "41", word: "carbs", at: 0.72 }, { n: "12", word: "fat", at: 0.55 }] }, now = Date.now();
  const say = (days) => webkit.messageHandlers.kevinhg.postMessage({ glance: { days } });
  webkit.messageHandlers.kevinhg.postMessage({ pictures: { blau: dot("#9bd32b"), rosie: dot("#ff48b0"), segi: dot("#5b9b1e"), gordo: dot("#b7d85a"), pylo: dot("#27b5b0") } });
  say([{ ...day, from: 0 }]);
  const button = (words, days) => { const one = Object.assign(document.createElement("button"), { textContent: words, onclick: () => { say(days); one.textContent = words + ", said"; } }); document.body.append(one); };
  button("A meal has sat", [{ ...day, from: 0, ask: { title: "Chicken and rice: how did it sit?", good: "sat-good", okay: "sat-okay", rough: "sat-rough" } }]);
  button("Over", [{ from: 0, lead: { n: "240", words: "cal over", at: 1, end: 0.84 }, macros: [{ n: "0", word: "protein", at: 1 }, { n: "18", word: "carbs", at: 0.9 }, { n: "9", word: "fat over", at: 1, end: 0.86 }] }]);
  const answered = () => { if (location.hash.startsWith("#sat")) at("out").textContent = `It sat ${location.hash.slice(5)}`; };
  addEventListener("hashchange", answered);
  answered();
}

let ears = null;
at("talk").onclick = () => {
  if (ears) return ears.stop();
  const Recognizer = globalThis.SpeechRecognition ?? globalThis.webkitSpeechRecognition;
  if (!Recognizer) { at("heard").textContent = "This page can't listen"; return; }
  ears = new Recognizer();
  Object.assign(ears, { lang: navigator.language || "en-US", continuous: true, interimResults: true });
  const said = [];
  const say = (what) => { said.push(what); at("heard").textContent = said.join(", "); };
  ears.onstart = () => say("Listening");
  ears.onaudiostart = () => say("microphone on");
  ears.onresult = () => { if (!said.includes("heard something")) say("heard something"); };
  ears.onerror = (e) => say(`error ${e.error} ${e.message ?? ""}`);
  ears.onend = () => { say("stopped"); ears = null; };
  ears.start();
};

at("photo").onchange = async (e) => {
  const files = [...e.currentTarget.files];
  const sizes = [];
  for (const file of files) {
    const bitmap = await createImageBitmap(file, { imageOrientation: "from-image" });
    const scale = Math.min(1, 1600 / Math.max(bitmap.width, bitmap.height));
    const canvas = Object.assign(document.createElement("canvas"), { width: Math.round(bitmap.width * scale), height: Math.round(bitmap.height * scale) });
    canvas.getContext("2d").drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    const blob = await new Promise((done) => canvas.toBlob(done, "image/jpeg", 0.82));
    const sent = await fetch("/api/photo", { method: "POST", headers: { "content-type": blob.type }, body: blob });
    sizes.push((await sent.json()).kept);
  }
  at("got").textContent = `Sent ${sizes.length}: ${sizes.join(", ")}`;
};

at("end").onclick = async () => {
  await fetch("/api/end", { method: "POST" });
  const next = await fetch("/api/me");
  at("out").textContent = next.status === 401 ? "Signed out. Reload to sign in again." : `Still in: ${next.status}`;
};
at("reload").onclick = () => location.reload();
'''
RULES = "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"


class Answer(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def send(self, status, body=b"", kind="text/html; charset=utf-8", **headers):
        body = body.encode() if isinstance(body, str) else body
        self.send_response(status)
        self.send_header("content-type", kind); self.send_header("content-length", str(len(body))); self.send_header("cache-control", "no-store")
        for name, value in headers.items(): self.send_header(name.replace("_", "-"), value)
        self.end_headers()
        self.wfile.write(body)

    def cookie(self, name):
        pairs = (one.strip().partition("=") for one in ";".join(self.headers.get_all("cookie") or []).split(";"))
        return next((value for key, _, value in pairs if key == name), None)

    def do_GET(self):
        path = urllib.parse.urlsplit(self.path).path
        if self.headers.get("host") == DOOR:
            return self.send(200, DOOR_PAGE % ASK, x_frame_options="DENY")
        if path == "/cdn-cgi/access/authorized":
            # Only for the browser that began it here.
            if self.cookie("CF_AppSession") not in begun: return self.send(400, "Invalid session")
            token = secrets.token_hex(16); signed_in.add(token)
            return self.send(302, location="/", set_cookie=f"CF_Authorization={token}; Max-Age=2592000; Path=/; Secure; HttpOnly")
        if self.cookie("CF_Authorization") not in signed_in:
            if "text/html" not in self.headers.get("accept", ""): return self.send(401, '{"error":"invalid_token"}', "application/json")
            one = secrets.token_hex(8); begun.add(one)
            return self.send(302, location=f"https://{DOOR}/cdn-cgi/access/login/{SITE}?redirect_url=%2F", set_cookie=f"CF_AppSession={one}; Max-Age=86400; Path=/; Secure; HttpOnly")
        if path == "/api/me": return self.send(200, "{}", "application/json")
        if path == "/api/list.csv": return self.send(200, "made up,1\n", "text/csv", content_disposition='attachment; filename="made-up-list.csv"')
        if path == "/page.js": return self.send(200, JS, "text/javascript")
        if path == "/page.css": return self.send(200, CSS, "text/css")
        self.send(200, PAGE, content_security_policy=RULES, referrer_policy="no-referrer")

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("content-length") or 0)); path = urllib.parse.urlsplit(self.path).path
        if self.headers.get("host") == DOOR:
            if path.endswith("/verify-code"): return self.send(200, DOOR_PAGE % CODE)
            return self.send(302, location=f"https://{SITE}/cdn-cgi/access/authorized?nonce=made-up")
        if self.cookie("CF_Authorization") not in signed_in: return self.send(401, "{}", "application/json")
        if path == "/api/end": signed_in.clear()
        self.send(200, json.dumps({"kept": f"{body[:3] == bytes([255, 216, 255]) and 'JPEG' or 'not a JPEG'} {len(body) > 1000 and 'whole' or 'empty'}"}), "application/json")


def openssl(*args): subprocess.run(["openssl", *args], cwd=folder, check=True, capture_output=True)
(folder / "ca.conf").write_text("[req]\ndistinguished_name=n\nx509_extensions=x\nprompt=no\n[n]\nCN=Made up for a Simulator check\n[x]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\nsubjectKeyIdentifier=hash\n")
(folder / "site.conf").write_text(f"basicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:{SITE},DNS:{DOOR}\n")
openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "2", "-config", "ca.conf", "-keyout", "ca.key", "-out", "ca.pem")
openssl("req", "-newkey", "rsa:2048", "-nodes", "-sha256", "-subj", f"/CN={SITE}", "-keyout", "site.key", "-out", "site.csr")
openssl("x509", "-req", "-sha256", "-days", "2", "-in", "site.csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial", "-extfile", "site.conf", "-out", "site.pem")

class Both(http.server.ThreadingHTTPServer):
    address_family = socket.AF_INET6
    def server_bind(self):
        self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        super().server_bind()

server = Both(("::", int(sys.argv[2]) if len(sys.argv) > 2 else 443), Answer)
tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); tls.load_cert_chain(folder / "site.pem", folder / "site.key")
server.socket = tls.wrap_socket(server.socket, server_side=True)
(folder / "hosts").write_text(f"{SITE}\n{DOOR}\n")
server.serve_forever()
