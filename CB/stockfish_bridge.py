import json
import os
import re
import subprocess
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

ENGINE = os.environ.get(
    "STOCKFISH_PATH",
    r"C:\JuegoX\Compressed\stockfish-windows-x86-64-universal\stockfish\stockfish-windows-x86-64-universal.exe",
)
PORT = int(os.environ.get("STOCKFISH_PORT", "8765"))
MOVE = re.compile(r"^[a-h][1-8][a-h][1-8][qrbn]?$")


class Engine:
    def __init__(self, path):
        self.lock = threading.Lock()
        self.proc = subprocess.Popen(
            [path],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        self.multipv = 1
        self.send("uci")
        self.wait_for("uciok")
        threads = max(1, (os.cpu_count() or 2) - 2)
        self.send(f"setoption name Threads value {threads}")
        self.send("setoption name Hash value 1024")
        self.send("isready")
        self.wait_for("readyok")

    def send(self, line):
        self.proc.stdin.write(line + "\n")
        self.proc.stdin.flush()

    def wait_for(self, token):
        while True:
            line = self.proc.stdout.readline()
            if not line:
                raise RuntimeError("stockfish closed")
            if line.startswith(token):
                return line

    def analyse(self, fen, multipv, movetime, depth, moves=()):
        with self.lock:
            if multipv != self.multipv:
                self.send(f"setoption name MultiPV value {multipv}")
                self.multipv = multipv
            self.send("isready")
            self.wait_for("readyok")
            self.send(f"position fen {fen}")
            go = f"go depth {depth}" if depth > 0 else f"go movetime {movetime}"
            if moves:
                go += " searchmoves " + " ".join(moves)
            self.send(go)
            lines, best_depth = {}, 0
            while True:
                line = self.proc.stdout.readline()
                if not line:
                    raise RuntimeError("stockfish closed")
                parts = line.split()
                if parts and parts[0] == "bestmove":
                    break
                if not parts or parts[0] != "info" or "pv" not in parts or "score" not in parts:
                    continue
                if "lowerbound" in parts or "upperbound" in parts:
                    continue
                info = {}
                d = int(parts[parts.index("depth") + 1]) if "depth" in parts else 0
                k = int(parts[parts.index("multipv") + 1]) if "multipv" in parts else 1
                s = parts.index("score")
                kind, value = parts[s + 1], int(parts[s + 2])
                pv = parts[parts.index("pv") + 1:]
                info["depth"] = d
                info[kind] = value
                info["uci"] = pv[0]
                info["pv"] = " ".join(pv)
                lines[k] = info
                best_depth = max(best_depth, d)
            sign = -1 if fen.split()[1] == "b" else 1
            out = []
            for k in sorted(lines):
                item = lines[k]
                entry = {"uci": item["uci"], "pv": item["pv"]}
                if "mate" in item:
                    entry["mate"] = item["mate"] * sign
                else:
                    entry["cp"] = item.get("cp", 0) * sign
                out.append(entry)
            return {"depth": best_depth, "lines": out}


engine = Engine(ENGINE)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/ping":
            return self.reply({"ok": True})
        if url.path != "/analyze":
            return self.reply({"error": "not found"}, 404)
        q = parse_qs(url.query)
        fen = q.get("fen", [""])[0]
        if len(fen.split()) < 4:
            return self.reply({"error": "bad fen"}, 400)
        try:
            multipv = max(1, min(8, int(q.get("multipv", ["1"])[0])))
            movetime = max(50, min(30000, int(q.get("movetime", ["1000"])[0])))
            depth = max(0, min(40, int(q.get("depth", ["0"])[0])))
            moves = [m for m in q.get("moves", [""])[0].split(",") if MOVE.match(m)][:16]
            if moves:
                multipv = min(multipv, len(moves))
            self.reply(engine.analyse(fen, multipv, movetime, depth, moves))
        except Exception as e:
            self.reply({"error": str(e)}, 500)

    def reply(self, data, code=200):
        body = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    print(f"Stockfish bridge on http://127.0.0.1:{PORT}", file=sys.stderr)
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
