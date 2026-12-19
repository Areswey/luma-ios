"""Loopback-only speech companion for the iOS simulator on this Mac."""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
from socket import MSG_PEEK
import select

from speech import VOICES, batch, encode, model, mx, np, usable

HOST = ("127.0.0.1", 49372)


class VoiceRequest(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass  # Do not retain text, request URLs or IP addresses.

    def reply(self, status, content=b"", content_type="text/plain"):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(content)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(content)

    def do_GET(self):
        if self.path == "/ready":
            return self.reply(200, b"Luma Qwen3-TTS")
        self.reply(404)

    def do_POST(self):
        try:
            if (self.headers.get("Host") != f"{HOST[0]}:{HOST[1]}" or self.headers.get("Origin")
                    or self.headers.get("X-Luma-Client") != "simulator"
                    or self.headers.get_content_type() != "application/json" or self.path != "/read"):
                return self.reply(403)
            size = int(self.headers.get("Content-Length",0))
            if not 1 <= size <= 8192:
                return self.reply(413)
            payload = json.loads(self.rfile.read(size))
            slot, texts = payload["speaker"], payload["passages"]
            if (type(slot) is not int or not 0 <= slot < len(VOICES)
                    or not isinstance(texts, list) or not 1 <= len(texts) <= 2
                    or any(not isinstance(t,str) or not 0 < len(t.strip()) <= 130 for t in texts)):
                return self.reply(400)
        except (KeyError, TypeError, ValueError):
            return self.reply(400)
        try:
            waves = [None]*len(texts)

            def pack(a):
                return encode(np.pad(a, (1200, 9600)))

            for seed in (317, 5131, 9042):
                missing = [i for i, wave in enumerate(waves) if wave is None]
                if not missing:
                    break
                if select.select([self.connection],[],[],0)[0] and not self.connection.recv(1,MSG_PEEK):
                    return
                for j,a in batch([(slot, texts[i]) for i in missing], seed+slot):
                    i = missing[j]
                    if usable(slot, texts[i], a):
                        waves[i] = pack(a)
            if None in waves:
                return self.reply(422)
            content=b"".join(len(w).to_bytes(4,"little")+w for w in waves)
            self.reply(200,content,"application/octet-stream")
        except (ConnectionError,TimeoutError):
            pass
        except Exception as exc:
            print("Voice generation failed:", type(exc).__name__,flush=True)
            self.reply(503)


class LocalServer(HTTPServer):
    def get_request(self):
        conn,addr=super().get_request()
        conn.settimeout(12)
        return conn,addr


if __name__ == "__main__":
    with LocalServer(HOST,VoiceRequest) as server:
        model()
        mx.set_cache_limit(768*1024**2)
        print("轻屿语音已就绪。仅在本机为模拟器配音。按 Control + C 停止。",flush=True)
        server.serve_forever()
