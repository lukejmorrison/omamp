#!/usr/bin/env python3
"""YouTube on this computer, for tests: fake-youtube.py FOLDER. Puts a yt-dlp into FOLDER/bin and
serves the sound it names over https. FOLDER/mode says what goes wrong: offline, junk, slow, robot."""
import http.server, os, ssl, stat, subprocess, sys

root = os.path.abspath(sys.argv[1])
os.makedirs(root + "/bin", exist_ok=True)
os.makedirs(root + "/www", exist_ok=True)
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=500:duration=5", "-ac", "2", "-c:a", "libopus", root + "/www/tone.webm"], check=True)
subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", root + "/key.pem", "-out", root + "/cert.pem", "-days", "2", "-subj", "/CN=127.0.0.1", "-addext", "subjectAltName=IP:127.0.0.1"], check=True, capture_output=True)


class Quiet(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args):
        super().__init__(*args, directory=root + "/www")

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Quiet)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(root + "/cert.pem", root + "/key.pem")
server.socket = context.wrap_socket(server.socket, server_side=True)
with open(root + "/bin/yt-dlp", "w") as file:
    file.write(r'''#!/usr/bin/env python3
import json, os, re, sys, time
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with open(root + "/asked", "a") as log: log.write(json.dumps(sys.argv[1:]) + "\n")
if "--version" in sys.argv: print("2026.01.01"); sys.exit()
mode, address = open(root + "/mode").read().strip() if os.path.exists(root + "/mode") else "", sys.argv[-1]
assert sys.argv[-2] == "--"
def fail(text): print("ERROR: " + text, file=sys.stderr); sys.exit(1)
if mode == "offline": fail("Unable to download webpage: [Errno -3] Temporary failure in name resolution")
if mode == "robot": fail("Sign in to confirm you're not a bot")
if mode == "junk": print("<html>"); sys.exit()
if mode == "slow": time.sleep(2)
def video(i, **more): return dict({"id": "goodsong%03d" % i, "title": "Band %d - Song %d (Official Video)" % (i, i), "channel": "Band%dVEVO" % i, "duration": 5}, **more)
one = re.search(r"[?&]v=([\w-]{11})", address); many = re.search(r"[?&]list=([\w-]+)", address); words = re.fullmatch(r"ytsearch(\d+):(.*)", address, re.S)
if one and one.group(1).startswith("gone"): fail("[youtube] %s: Video unavailable" % one.group(1))
if any("http_headers" in part for part in sys.argv): print(json.dumps(dict(video(int(one.group(1)[-3:])), url="https://127.0.0.1:PORT/tone.webm", http_headers={"User-Agent": "test", "Cookie": "x"})))
elif words: print(json.dumps({"entries": [video(i) for i in range(1, 1 + min(3, int(words.group(1))))] + [{"id": "UCchannel", "title": "not a song"}, None]}))
elif many and "--no-playlist" not in sys.argv:
    if many.group(1).startswith("PLgone"): fail("The playlist does not exist.")
    size = 600 if many.group(1).startswith("PLlong") else 4
    print(json.dumps({"title": "Night <b>drive</b>\n; rm -rf ~", "playlist_count": size + 1, "entries": [video(i) for i in range(1, size + 1)] + [{"id": "deleted0001", "title": "[Deleted video]"}]}))
else: print(json.dumps(video(int(one.group(1)[-3:]))))
'''.replace("PORT", str(server.server_address[1])))
os.chmod(root + "/bin/yt-dlp", stat.S_IRWXU)
print("ready", flush=True)
server.serve_forever()
