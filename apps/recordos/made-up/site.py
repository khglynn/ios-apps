"""Record OS as it's about to be, at its own address, for the Simulator: site.py <folder>. The page's half of this app is khglynn/recordOS#30,
and until that's live this passes on the copy Vercel makes of it. Once it is, this file and the word MadeUp in Checks.swift can go, and the
checks use the site itself.

It makes its own certificate each time and leaves ca.pem and hosts in the folder, as apps/gut/made-up/site.py does."""
import http.client, http.server, pathlib, re, socket, ssl, subprocess, sys

SITE, COPY = "record-os.kevinhg.com", "record-os-git-gabby-three-iphone-apps-kevinhg.vercel.app"
folder = pathlib.Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)


class Answer(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def do_GET(self):
        there = http.client.HTTPSConnection(COPY, timeout=30)
        there.request("GET", self.path, headers={"Host": COPY, "Accept": self.headers.get("accept", "*/*")})
        said = there.getresponse(); body = said.read()
        if "text/html" in (said.getheader("content-type") or ""): body = re.sub(rb"<script[^>]*vercel\.live[^>]*>.*?</script>", b"", body, flags=re.S)   # Vercel's own button, on its copies only
        self.send_response(said.status)
        for name in ("content-type", "cache-control", "location"):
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
