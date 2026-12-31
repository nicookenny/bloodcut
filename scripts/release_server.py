#!/usr/bin/env python3
"""
BloodCut Local & LAN Release Server (zero dependencies).
Serves ~/.bloodcut/releases/ (or --dir) with no-cache on latest.json so every
connected Mac immediately sees new publishes and auto-updates with SHA-256 verification.
"""
import argparse
import http.server
import json
import os
import socket
import subprocess
import threading

downloads_lock = threading.Lock()
downloads_count = 0


def detect_lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def detect_tailscale_ip() -> str:
    try:
        out = subprocess.check_output(
            ["tailscale", "ip", "-4"], stderr=subprocess.DEVNULL, timeout=1.5
        ).decode().strip().splitlines()
        return out[0] if out else ""
    except Exception:
        return ""


def make_handler(root_dir: str):
    class ReleaseHandler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=root_dir, **kwargs)

        def end_headers(self):
            self.send_header("Access-Control-Allow-Origin", "*")
            if self.path.endswith(".json") or self.path == "/status":
                self.send_header("Cache-Control", "no-store, max-age=0")
            super().end_headers()

        def do_GET(self):
            global downloads_count
            if self.path == "/status":
                latest_path = os.path.join(root_dir, "latest.json")
                latest = {}
                if os.path.exists(latest_path):
                    try:
                        latest = json.load(open(latest_path))
                    except Exception:
                        pass
                with downloads_lock:
                    cnt = downloads_count
                body = json.dumps({
                    "ok": True,
                    "version": latest.get("version", ""),
                    "build": latest.get("build", 0),
                    "sha256": latest.get("sha256", ""),
                    "downloads": cnt,
                }, indent=2).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            if self.path.endswith(".zip"):
                with downloads_lock:
                    downloads_count += 1
            super().do_GET()

        def log_message(self, fmt, *args):
            print(f"[BloodCut Release Server] {self.address_string()} - {fmt % args}", flush=True)

    return ReleaseHandler


def main():
    p = argparse.ArgumentParser(description="BloodCut Local/LAN Release Feed Server")
    p.add_argument("--dir", default=os.path.expanduser("~/.bloodcut/releases"), help="Releases folder")
    p.add_argument("--host", default="0.0.0.0", help="Bind host")
    p.add_argument("--port", type=int, default=8787, help="Bind port")
    args = p.parse_args()

    os.makedirs(args.dir, exist_ok=True)
    lan_ip = detect_lan_ip()
    ts_ip = detect_tailscale_ip()

    print(f"\nBloodCut Release Server escuchando en {args.host}:{args.port}")
    print(f"  Carpeta:   {args.dir}")
    print(f"  Localhost: http://127.0.0.1:{args.port}/latest.json")
    print(f"  Red local: http://{lan_ip}:{args.port}/latest.json")
    if ts_ip:
        print(f"  Tailscale: http://{ts_ip}:{args.port}/latest.json")
    print(f"  Estado:    http://127.0.0.1:{args.port}/status\n", flush=True)

    httpd = http.server.ThreadingHTTPServer((args.host, args.port), make_handler(args.dir))
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nServidor detenido.")
        httpd.server_close()


if __name__ == "__main__":
    main()
