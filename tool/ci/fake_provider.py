#!/usr/bin/env python3
"""Подписка-заглушка для проверки на эмуляторе: шаблон как у панели Remnawave
(страны через exclude-filter, повторяющиеся кнопки), серверы ненастоящие.
Эмулятор видит компьютер по адресу 10.0.2.2."""
import base64
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOSTS = ["🇸🇪 Швеция 2", "🇫🇮 Финляндия 1", "🇩🇪 Германия 1", "🇵🇱 Польша 1"]

def country(name, word):
    return f"""  - name: {name}
    type: fallback
    hidden: true
    url: http://www.gstatic.com/generate_204
    interval: 300
    exclude-filter: '^(?!.*({word})).*$'
    proxies: [{", ".join(json.dumps(h, ensure_ascii=False) for h in HOSTS)}]
"""

YAML = "proxies:\n" + "".join(
    f'  - {{name: "{h}", type: vless, server: 192.0.2.{i + 1}, port: 443, uuid: 00000000-0000-0000-0000-00000000000{i}, tls: true, servername: example.org, network: tcp}}\n'
    for i, h in enumerate(HOSTS)
) + """proxy-groups:
  - name: Сервер VPN
    type: select
    proxies: [Авто, 🇸🇪 Швеция, 🇫🇮 Финляндия, 🇩🇪 Германия]
  - name: YouTube
    type: select
    proxies: [Авто, 🇸🇪 Швеция]
""" + country("🇸🇪 Швеция", "Швеция") + country("🇫🇮 Финляндия", "Финляндия") + country("🇩🇪 Германия", "Германия") + """  - name: Авто
    type: fallback
    hidden: true
    url: http://www.gstatic.com/generate_204
    interval: 300
    proxies: [""" + ", ".join(json.dumps(h, ensure_ascii=False) for h in HOSTS) + """]
rules:
  - MATCH,Сервер VPN
"""

def b64(s):
    return "base64:" + base64.b64encode(s.encode()).decode()

HEADERS = {
    "profile-title": b64("Проверка CI"),
    "subscription-userinfo": "upload=1073741824; download=3221225472; total=107374182400; expire=4102444800",
    "profile-update-interval": "12",
    "support-url": "https://t.me/example_support",
    "profile-web-page-url": "https://example.org/lk",
    "fixerror-buttons": json.dumps([
        {"text": "Канал", "url": "https://t.me/example_news"},
        {"text": "Помощь", "url": "https://example.org/help", "icon": "help"},
        {"text": "Личный кабинет", "url": "https://example.org/lk/"},
    ], ensure_ascii=False),
}

class H(BaseHTTPRequestHandler):
    def do_GET(self):
        body = YAML.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/yaml; charset=utf-8")
        for k, v in HEADERS.items():
            self.send_header(k, v.encode("utf-8").decode("latin-1"))
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass

if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8765), H).serve_forever()
