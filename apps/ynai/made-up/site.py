"""ynai.app as it's about to be, for the Simulator: site.py <folder>. The page's half of this app is khglynn/ynai#172, and its repo is private,
so until that's live this passes on the page that is and adds what the new one says to the app, in the same words (NEW, below). Once it's live,
this file and the word MadeUp in Checks.swift can go, and the checks use the site itself.

It makes its own certificate each time and leaves ca.pem and hosts in the folder, as apps/gut/made-up/site.py does."""
import http.client, http.server, pathlib, socket, ssl, subprocess, sys

SITE = "ynai.app"
WHERE = socket.gethostbyname(SITE)          # now, before this Mac is told that the site is this Mac
folder = pathlib.Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)

NEW = """<style>.top-3 { top: max(.75rem, env(safe-area-inset-top)) }</style><script>(() => {
  const app = window.webkit?.messageHandlers?.kevinhg; if (!app) return
  const add = (tag, words, css) => { const one = document.createElement(tag); one.textContent = words; one.style.cssText = 'position:fixed;left:50%;transform:translateX(-50%);z-index:99;white-space:nowrap;border-radius:99px;font:700 14px Fredoka,ui-rounded,sans-serif;' + css; document.body.append(one); return one }
  const ask = () => { if (!document.hidden) app.postMessage({ filings: true }) }
  addEventListener('load', () => setTimeout(() => {
    const bell = add('button', 'Ding my lock screen!', 'bottom:34px;height:44px;padding:0 20px;background:#fbbf24;color:#78350f')
    bell.onclick = () => app.postMessage({ purchase: { id: '1', payee: 'H-E-B', amount: '$127.43', looks: 'Groceries', other: 'Dining Out' } })
    addEventListener('purchase-sent', (e) => { bell.textContent = e.detail.seconds ? 'Lock your phone. Here it comes!' : 'Notifications are off. Flip ’em on!' })
    addEventListener('filings', (e) => { app.postMessage({ heard: e.detail.filings.map((one) => one.id) }); for (const { category } of e.detail.filings) add('div', category ? `STAMPED! H-E-B is in ${category}.` : 'H-E-B, pick another', 'top:95px;padding:8px 16px;background:#16a34a;color:#fff') })
    addEventListener('purchase-filed', ask); document.addEventListener('visibilitychange', ask); ask()
  }, 1500))
})()</script>"""


class There(http.client.HTTPSConnection):
    def connect(self): self.sock = ssl.create_default_context().wrap_socket(socket.create_connection((WHERE, 443), 30), server_hostname=SITE)


class Answer(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def do_GET(self):
        there = There(SITE)
        there.request("GET", self.path, headers={"Host": SITE, "Accept": self.headers.get("accept", "*/*")})
        said = there.getresponse(); body = said.read()
        if "text/html" in (said.getheader("content-type") or ""): body = body.replace(b"</body>", NEW.encode() + b"</body>").replace(b'initial-scale=1"', b'initial-scale=1, viewport-fit=cover"', 1)
        self.send_response(said.status)
        for name in ("content-type", "location"):
            if said.getheader(name): self.send_header(name, said.getheader(name))
        self.send_header("content-length", str(len(body))); self.end_headers(); self.wfile.write(body)


def openssl(*args): subprocess.run(["openssl", *args], cwd=folder, check=True, capture_output=True)
(folder / "ca.conf").write_text("[req]\ndistinguished_name=n\nx509_extensions=x\nprompt=no\n[n]\nCN=Made up for a Simulator check\n[x]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\nsubjectKeyIdentifier=hash\n")
(folder / "site.conf").write_text(f"basicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:{SITE}\n")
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
(folder / "hosts").write_text(f"{SITE}\n")
server.serve_forever()
