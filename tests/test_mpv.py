#!/usr/bin/env python3
"""scripts/omamp-mpv.py with the real mpv, playing into nothing: files, a made-up YouTube, and what
goes wrong. Skips itself where mpv is not installed."""
import glob, json, os, shutil, subprocess, sys, tempfile, threading, time, unittest
from urllib.parse import quote

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


@unittest.skipUnless(shutil.which("mpv") and shutil.which("ffmpeg"), "mpv and ffmpeg are not installed")
class Engine(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.home = tempfile.mkdtemp()
        subprocess.run([sys.executable, ROOT + "/tests/fixtures/make-music.py", cls.home + "/m"], check=True)
        cls.tube = subprocess.Popen([sys.executable, ROOT + "/tests/fixtures/fake-youtube.py", cls.home + "/tube"], stdout=subprocess.PIPE, text=True)
        assert cls.tube.stdout.readline() == "ready\n"

    @classmethod
    def tearDownClass(cls):
        cls.tube.kill(); cls.tube.communicate(); shutil.rmtree(cls.home)

    def setUp(self):
        self.before = self.folders()
        self.talk = subprocess.Popen([sys.executable, "-I", ROOT + "/scripts/omamp-mpv.py"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
            env=dict(os.environ, OMAMP_MPV_AO="null", OMAMP_MPV_CA=self.home + "/tube/cert.pem", PATH=self.home + "/tube/bin:" + os.environ["PATH"]))
        self.said, self.serial = [], 0
        self.ear = threading.Thread(target=lambda: self.said.extend(iter(lambda: json.loads(self.talk.stdout.readline() or '{"t":"end"}'), {"t": "end"})), daemon=True)
        self.ear.start()

    def tearDown(self):
        self.talk.stdin.close()
        self.assertEqual(self.talk.wait(8), 0)
        self.ear.join(); self.talk.stdout.close()
        self.assertEqual(self.folders(), self.before)

    @staticmethod
    def folders(): return sorted(glob.glob((os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()) + "/omamp-*"))

    def do(self, **what): self.talk.stdin.write(json.dumps(what) + "\n"); self.talk.stdin.flush()

    def load(self, uri, **more):
        self.serial += 1
        self.do(do="load", id=self.serial, uri=uri if uri is None or ":" in uri else "file://" + quote(self.home + "/m/" + uri), **more)

    def till(self, fits, seconds=10):
        end = time.time() + seconds
        while time.time() < end:
            for one in list(self.said):
                if one.get("id") == self.serial and fits(one): return one
            time.sleep(.02)
        self.fail("never: %s" % self.said[-3:])

    def test_playing(self):
        self.do(do="eq", on=True, preamp=.2, bands=[.5] * 10); self.do(do="volume", to=60)
        self.load("Neon/01 First.flac")
        first = self.till(lambda one: one.get("position", 0) > .2)
        self.assertEqual((first["duration"], first["samplerate"], first["channels"], first["playing"]), (6, 44100, 2, True))
        for i in range(60): self.do(do="eq", on=i % 7 > 0, preamp=.2, bands=[(i % 20 - 10) / 10] * 10)
        self.do(do="seek", to=4); self.till(lambda one: one.get("position", 0) >= 4)
        self.do(do="pause"); self.till(lambda one: one["t"] == "state" and not one["playing"])
        time.sleep(.3); quiet = len(self.said); time.sleep(.7)
        self.assertEqual(len(self.said), quiet)
        self.do(do="play"); self.till(lambda one: one["t"] == "eof", 5)
        self.assertEqual([one for one in self.said if one["t"] == "error"], [])

    def test_every_format(self):
        subprocess.run([sys.executable, ROOT + "/tests/fixtures/make-music.py", self.home + "/m/formats", "formats"], check=True)
        files = sorted(glob.glob(self.home + "/m/formats/*"))
        self.assertEqual(len(files), 17)
        for one in files:
            self.load("file://" + quote(one)); self.till(lambda said: said.get("position", 0) > .05 and not said["loading"])

    def test_silent_until_heard(self):
        """Loading is over only once there is sound, and never comes back while the song runs."""
        self.do(do="warm"); self.load("yt:goodsong001")
        self.till(lambda one: one.get("position", 0) > .4)
        mine = [one["loading"] for one in self.said if one.get("id") == self.serial and one["t"] == "state"]
        self.assertEqual(mine, sorted(mine, reverse=True)); self.assertTrue(mine[0]); self.assertFalse(mine[-1])
        self.assertTrue(all(one["position"] == 0 for one in self.said if one.get("id") == self.serial and one["loading"]))

    def test_known_address(self):
        """The link was looked at already: YouTube is not asked again. A wrong address is asked for anew, once."""
        def asked():
            with open(self.home + "/tube/asked") as file: return file.read().count("\n")
        self.load("yt:goodsong050"); self.till(lambda one: one.get("position", 0) > .05)
        with open(self.home + "/tube/bin/yt-dlp") as file: port = file.read().split("https://127.0.0.1:")[1].split("/")[0]
        before = asked()
        self.load("yt:goodsong051", stream={"url": "https://127.0.0.1:%s/tone.webm" % port, "agent": "test", "age": 3}); self.till(lambda one: one.get("position", 0) > .05)
        self.assertEqual(asked(), before)
        for number, stream in ((52, {"url": "https://127.0.0.1:%s/gone.webm" % port}), (53, {"url": "file:///etc/passwd"}), (54, {"url": "https://127.0.0.1:%s/tone.webm" % port, "age": 5000}), (55, "x"), (56, {"url": 7})):
            before = asked(); self.load("yt:goodsong0%d" % number, stream=stream); self.till(lambda one: one.get("position", 0) > .05)
            self.assertEqual(asked(), before + 1, stream)

    def test_odd_names(self):
        for name in ("odd/--help.mp3", "odd/new\nline #1 100%?.wav", "odd/$(touch pwned); rm -rf ~ `id` 'q' \"dq\".mp3", "夏祭り/01 真夜中のラムネ.opus", "夏祭り/02 りんご飴.ogg", "Lime & Soda - Counter Seat.m4a"):
            self.load(name); self.till(lambda one: one.get("position", 0) > .05)
        self.assertFalse(os.path.exists("pwned"))

    def test_not_music(self):
        for uri in ("odd/broken.mp3", "odd/empty.flac", "odd/words.mp3", "odd/gone.mp3", "http://x/y.mp3", "/etc/passwd", "file:///etc/passwd", "file://host/x", "yt:../../../x", None):
            self.load(uri); self.assertTrue(self.till(lambda one: one["t"] == "error")["text"], uri)
        self.talk.stdin.write('garbage\n[]\n{"do":"load","id":"x","start":"nan"}\n{"do":"eq","bands":[1,"a"]}\n{"do":"seek"}\n')
        self.load("Neon/02 Second.mp3"); self.till(lambda one: one.get("position", 0) > .05)

    def test_youtube(self):
        self.load("yt:goodsong001"); self.till(lambda one: one.get("position", 0) > .1)
        self.do(do="prepare", uri="yt:goodsong002", quality="best"); time.sleep(.6)
        began = time.time(); self.load("yt:goodsong002"); self.till(lambda one: one.get("position", 0) > .05)
        self.assertLess(time.time() - began, 1.5)
        self.till(lambda one: one["t"] == "eof")
        self.load("yt:gone0000001"); self.assertIn("not available", self.till(lambda one: one["t"] == "error")["text"])
        with open(self.home + "/tube/mode", "w") as file: file.write("offline")
        try:
            self.load("yt:goodsong009"); self.assertIn("internet", self.till(lambda one: one["t"] == "error")["text"])
        finally: os.remove(self.home + "/tube/mode")

    def test_skipping_fast(self):
        """Thirty songs asked for at once: the last one plays and nothing is said of the others after it."""
        for i in range(30): self.load(("Neon/01 First.flac", "yt:goodsong%03d" % i, "odd/broken.mp3")[i % 3])
        self.load("Neon/03 Third.wav"); self.till(lambda one: one.get("position", 0) > .1)
        last = max(i for i, one in enumerate(self.said) if one.get("id") != self.serial) if any(one.get("id") != self.serial for one in self.said) else -1
        mine = min(i for i, one in enumerate(self.said) if one.get("id") == self.serial)
        self.assertLess(last, mine)


if __name__ == "__main__":
    unittest.main()
