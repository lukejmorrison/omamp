#!/usr/bin/env python3
"""scripts/omamp-library.py: files on this computer, mixed playlists, likes and YouTube links, with
a made-up music folder and a made-up yt-dlp; and the commands of the command line that use it."""
import glob, importlib.machinery, importlib.util, json, os, pty, select, shutil, sqlite3, subprocess, sys, tempfile, threading, time, unittest, urllib.parse, wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMAND = next(ROOT + "/scripts/" + name for name in ("omamp", "omamp") if os.path.exists(ROOT + "/scripts/" + name))
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("omamp_library", ROOT + "/scripts/omamp-library.py")
library = importlib.util.module_from_spec(spec)
spec.loader.exec_module(library)
cli_loader = importlib.machinery.SourceFileLoader("omamp_cli", COMMAND)
cli_spec = importlib.util.spec_from_loader(cli_loader.name, cli_loader)
cli = importlib.util.module_from_spec(cli_spec)
cli_loader.exec_module(cli)

SHELL = r'''#!/usr/bin/env python3
import json, os, sys
home = os.path.dirname(os.path.abspath(__file__)); target, function, *args = sys.argv[1:]
with open(home + "/asked", "a") as log: log.write(json.dumps([function] + args) + "\n")
own = os.path.exists(home + "/own")
if function == "status": print(json.dumps({"connected": False, "playing": True, "ownQueue": own, "source": "local", "trackId": "file:///x.mp3", "uri": "file:///x.mp3", "title": "X", "artist": "Y", "album": "", "positionSeconds": 1, "lengthSeconds": 9, "volume": 50, "shuffle": False, "repeat": "off", "device": "This computer", "queueLength": 1, "queue": [{"uri": "yt:goodsong001", "title": "Song", "artist": "Band", "source": "youtube"}]}))
elif function == "control": print("ok")
elif function == "bring": print("j1")
elif function == "apiPoll": print(json.dumps({"done": True, "ok": True, "data": {"songs": 3, "first": {"title": "Song", "artist": "Band", "uri": "yt:goodsong001"}, "left_out": ""}, "error": ""}))
else: print("error: Spotify is not connected")
'''


def spotify(i): return {"uri": "spotify:track:s%d" % i, "name": "Song %d" % i, "subtitle": "Band", "album": "LP", "durationMs": 200000, "imageUrl": "https://i.scdn.co/x", "externalUrl": "https://open.spotify.com/track/s%d" % i}


class Case(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.home = tempfile.mkdtemp()
        cls.music = cls.home + "/Mu%sic's \"best\"" % "%"
        subprocess.run([sys.executable, ROOT + "/tests/fixtures/make-music.py", cls.music], check=True)
        cls.tube = subprocess.Popen([sys.executable, ROOT + "/tests/fixtures/fake-youtube.py", cls.home + "/tube"], stdout=subprocess.PIPE, text=True)
        assert cls.tube.stdout.readline() == "ready\n"
        cls.kept = dict(os.environ)
        os.environ.update(XDG_CACHE_HOME=cls.home + "/cache", XDG_CONFIG_HOME=cls.home + "/config", HOME=cls.home, PATH=cls.home + "/tube/bin:" + os.environ["PATH"])
        library.covers.home = cls.home + "/cache/" + library.STATE_NAME + "/covers"

    @classmethod
    def tearDownClass(cls):
        cls.tube.kill()
        cls.tube.communicate()
        os.environ.clear()
        os.environ.update(cls.kept)
        shutil.rmtree(cls.home)

    def setUp(self):
        self.dir = tempfile.mkdtemp(dir=self.home)
        self.db = os.environ["OMAMP_LIBRARY_DB"] = self.dir + "/library.db"
        self.base = library.connect()
        self.addCleanup(self.base.close)

    def mode(self, text):
        with open(self.home + "/tube/mode", "w") as file:
            file.write(text)
        self.addCleanup(lambda: os.path.exists(self.home + "/tube/mode") and os.remove(self.home + "/tube/mode"))

    def scan(self):
        return library.scan(self.base, library.add_folder(self.base, self.music))

    def names(self, which): return [one["name"] for one in library.playlist(self.base, which)["tracks"]]


class Files(Case):
    def test_scan(self):
        said = self.scan()
        self.assertEqual(said["count"], 9)
        songs = {one["name"]: one for one in library.local(self.base)}
        first = songs["First Light"]
        self.assertEqual((first["subtitle"], first["album"], first["durationMs"], first["source"], first["samplerate"]), ("The Night Clerks", "Neon", 6000, "local", 44100))
        # Its own cover, the album's for a file without one, and the picture beside the files.
        for name in ("First Light", "Second Shift", "Third Rail", "真夜中のラムネ", "りんご飴"):
            path = library.path_of(songs[name]["imageUrl"])
            self.assertTrue(path.startswith(self.home), path)
            with open(path, "rb") as file: self.assertEqual(file.read(2), b"\xff\xd8", name)
            self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
        self.assertEqual((songs["Counter Seat"]["subtitle"], songs["Counter Seat"]["imageUrl"]), ("Lime & Soda", ""))
        self.assertEqual(glob.glob(self.home + "/**/pwned", recursive=True) + glob.glob("pwned"), [])
        self.assertEqual(os.stat(self.db).st_mode & 0o777, 0o600)
        # Again: nothing to read. One file changed, one gone: only those.
        self.assertEqual(library.scan(self.base)["read"], 0)
        extra = self.music + "/extra.wav"
        for seconds in (1, 2):
            with wave.open(extra, "wb") as file:
                file.setparams((1, 2, 8000, 0, "NONE", "")); file.writeframes(b"\0\1" * 8000 * seconds)
            self.assertEqual(library.scan(self.base)["read"], 1)
        os.remove(extra)
        self.assertEqual((library.scan(self.base)["gone"], library.local_count(self.base)), (1, 9))

    def test_scan_progress(self):
        news = []
        said = library.scan(self.base, library.add_folder(self.base, self.music), progress=news.append)
        self.assertEqual(said["count"], 9)
        looking = [one for one in news if one.get("phase") == "looking"]
        self.assertTrue(looking)
        self.assertTrue(all(one["path"].startswith(self.music) and os.path.isdir(one["path"]) for one in looking))
        self.assertEqual(looking[-1]["found"], said["found"])
        reading = [one for one in news if one.get("phase") == "reading" and one.get("done")]
        self.assertTrue(reading)
        self.assertEqual((reading[-1]["done"], reading[-1]["total"], reading[-1]["found"]), (said["found"], said["found"], said["found"]))
        self.assertTrue(reading[-1]["path"].startswith(self.music))
        # The player callback stays the old {done, total} events. Those fire only when a
        # batch is kept, so this needs more new files than one batch holds.
        extra = self.dir + "/tell-batch"
        os.mkdir(extra)
        for number in range(201):
            with wave.open("%s/%03d.wav" % (extra, number), "wb") as file:
                file.setparams((1, 2, 8000, 0, "NONE", "")); file.writeframes(b"\0\1" * 80)
        player = []
        try:
            library.scan(self.base, library.add_folder(self.base, extra), tell=player.append)
        finally:
            library.remove_folder(self.base, extra)
        self.assertTrue(player)
        self.assertTrue(all(set(one) == {"done", "total"} for one in player))
        self.assertTrue(all(0 < one["done"] <= one["total"] for one in player))

    def test_drive_unplugged(self):
        self.scan()
        os.rename(self.music, self.music + "-away")
        try:
            self.assertEqual((library.scan(self.base)["gone"], library.local_count(self.base), library.folders(self.base)[0]["there"]), (0, 9, False))
        finally:
            os.rename(self.music + "-away", self.music)
        library.remove_folder(self.base, library.folders(self.base)[0]["path"])
        self.assertEqual(library.local_count(self.base), 0)

    def test_search(self):
        self.scan()
        for words, names in (("night light", ["First Light"]), ("ラムネ", ["真夜中のラムネ"]), ("100%", ["new line #1 100%?"]), ("_", []), ("%' OR 1=1 --", []), ("", []), ("neon SECOND", ["Second Shift"])):
            self.assertEqual([one["name"] for one in library.search(self.base, words)], names, words)

    def test_take(self):
        said = library.take(self.base, ["file://" + self.music.replace("%", "%25") + "/list.m3u8"])
        self.assertEqual([one["uri"][:5] for one in said["tracks"]], ["file:", "file:", "yt:dQ"])
        self.assertNotIn("passwd", json.dumps(said))
        self.assertEqual(library.take(self.base, ["/etc/passwd", "http://x/y.mp3", self.music + "/odd/notes.txt", self.music + "/odd/broken.mp3", self.music + "/no/such.mp3"])["tracks"], [])
        self.assertEqual(len(library.take(self.base, [self.music + "/Neon"])["tracks"]), 3)

    def test_every_format(self):
        """Dropped as file managers write it: percent signs, other alphabets, and with this computer's name."""
        folder = self.home + "/formats"
        subprocess.run([sys.executable, ROOT + "/tests/fixtures/make-music.py", folder, "formats"], check=True)
        files = sorted(glob.glob(folder + "/*"))
        self.assertEqual({os.path.splitext(one)[1] for one in files}, set(library.SOUND))
        for front in ("file://", "file://localhost", "file://LOCALHOST"):
            said = library.take(self.base, [front + urllib.parse.quote(one) for one in files])
            self.assertEqual((len(said["tracks"]), said["skipped"]), (len(library.SOUND), 0), front)
            self.assertEqual([one["uri"] for one in said["tracks"]], ["file://" + urllib.parse.quote(one) for one in files])
        # (A bare .aac holds no length: it is an estimate.)
        for one in said["tracks"]: self.assertTrue(1900 <= one["durationMs"] <= (2600 if one["path"].endswith(".aac") else 2200), one)
        self.assertEqual(library.take(self.base, ["file://elsewhere" + files[0]])["tracks"], [])

    def test_foolish_folders(self):
        for path in ("/", self.music + "/nowhere", "relative/../../..x"):
            with self.assertRaises(library.LibraryError): library.add_folder(self.base, path)

    def test_ten_thousand(self):
        rows = [("file:///m/%d.mp3" % i, "/m/%d.mp3" % i, "Song %d" % i, "Artist %d ラムネ" % (i % 500), "Album %d" % (i % 900), i % 12, 200000, library.plain("Song %d Artist %d ラムネ Album %d" % (i, i % 500, i % 900))) for i in range(10000)]
        with library.change(self.base):
            self.base.executemany("INSERT INTO local_tracks(uri, path, title, artist, album, track_no, duration_ms, words, good, folder, mtime, size) VALUES(?,?,?,?,?,?,?,?,1,'m',0,0)", rows)
        took = []
        for words in ("song 77", "artist 499", "ラムネ", "album 12 song", "nothing like it", "s") * 5:
            began = time.perf_counter(); library.search(self.base, words, 60); took.append(1000 * (time.perf_counter() - began))
        self.assertLess(sorted(took)[len(took) * 9 // 10], 20, took)
        print("search in 10,000 songs: middle %.1f ms, worst %.1f ms" % (sorted(took)[len(took) // 2], max(took)))


class Lists(Case):
    def test_mixed(self):
        self.scan()
        local = library.search(self.base, "first light")[0]
        tube = library.youtube_look("https://youtu.be/goodsong007")["song"]
        made = library.create(self.base, "Every'thing\"; DROP TABLE playlists;--", [spotify(1), local, tube, spotify(1)])
        self.assertEqual((made["total"], made["sources"]), (4, 3))
        kept = library.playlist(self.base, made["uri"])["tracks"]
        self.assertEqual([(one["uri"], one["playlistPosition"]) for one in kept], [("spotify:track:s1", 0), (local["uri"], 1), ("yt:goodsong007", 2), ("spotify:track:s1", 3)])
        self.assertEqual(kept[0]["externalUrl"], "https://open.spotify.com/track/s1")
        library.move(self.base, made["id"], 2, 0, "yt:goodsong007")
        self.assertEqual(self.names(made["id"]), ["Song 7", "Song 1", "First Light", "Song 1"])
        with self.assertRaises(library.LibraryError): library.move(self.base, made["id"], 2, 0, "yt:goodsong007")
        # Only the very song that was pointed at goes, and not when the list has changed since.
        self.assertEqual(library.remove(self.base, made["id"], [{"at": 3, "uri": "spotify:track:s1"}, {"at": 0, "uri": "spotify:track:s1"}, {"at": -1}, "x"])["removed"], 1)
        self.assertEqual(self.names(made["id"]), ["Song 7", "Song 1", "First Light"])
        gone = library.delete(self.base, made["id"])
        self.assertEqual((len(gone["tracks"]), library.playlists(self.base)), (3, []))
        self.assertEqual(self.base.execute("SELECT COUNT(*) FROM playlist_tracks").fetchone()[0], 0)
        self.assertEqual(library.create(self.base, gone["name"], gone["tracks"])["total"], 3)

    def test_refused(self):
        for bad in ("http://x/y.mp3", "file://host/x.mp3", "spotify:album:a", "yt:short", "", "javascript:alert(1)"):
            with self.assertRaises(library.LibraryError, msg=bad): library.create(self.base, "x", [{"uri": bad, "name": "x"}])
        self.assertEqual(library.playlists(self.base), [])
        with self.assertRaises(library.LibraryError): library.create(self.base, "  ")

    def test_export_and_back(self):
        self.scan()
        songs = library.local(self.base) + [library.youtube_look("https://youtu.be/goodsong002")["song"]]
        made = library.create(self.base, "Out", songs)
        said = library.export(self.base, made["id"], self.dir + "/out")
        self.assertTrue(said["path"].endswith("/out.m3u8"))
        back = library.take(self.base, [said["path"]])["tracks"]
        self.assertEqual([one["uri"] for one in back], [one["uri"] for one in songs])
        self.assertEqual((back[-1]["name"], back[-1]["subtitle"]), ("Song 2", "Band 2"))
        with self.assertRaises(library.LibraryError): library.export(self.base, made["id"], "/proc/no/such/place.m3u8")

    def test_likes(self):
        tube = library.youtube_look("https://youtu.be/goodsong002")["song"]
        library.set_like(self.base, tube, True); library.set_like(self.base, tube, True)
        self.assertEqual([one["uri"] for one in library.likes(self.base)], ["yt:goodsong002"])
        library.set_like(self.base, tube, False)
        self.assertEqual(library.likes(self.base), [])
        with self.assertRaises(library.LibraryError): library.set_like(self.base, spotify(1), True)

    def test_many_at_once(self):
        """The window and the command line write to one library at the same time."""
        made, wrong = library.create(self.base, "Busy"), []
        def work(n):
            try:
                base = library.connect()
                for i in range(25): library.add(base, made["id"], [spotify(n * 100 + i)])
                base.close()
            except Exception as error: wrong.append(error)
        crowd = [threading.Thread(target=work, args=(n,)) for n in range(6)]
        for one in crowd: one.start()
        for one in crowd: one.join()
        self.assertEqual((wrong, library.one_playlist(self.base, made["id"])["total"]), ([], 150))
        self.assertEqual([one["playlistPosition"] for one in library.playlist(self.base, made["id"])["tracks"]], list(range(150)))


class YouTube(Case):
    def test_links(self):
        good = {"https://www.youtube.com/watch?v=goodsong001": ("goodsong001", ""), "youtu.be/goodsong001?t=5": ("goodsong001", ""), "https://music.youtube.com/watch?v=goodsong001&list=PLabc123456": ("goodsong001", "PLabc123456"),
                "https://www.youtube.com/playlist?list=PLabc123456": ("", "PLabc123456"), "https://www.youtube.com/shorts/goodsong001": ("goodsong001", "")}
        for text, want in good.items():
            said = library.youtube_link(text)
            self.assertEqual((said["video"], said["list"]), want, text)
        for text in ("https://youtube.com.evil.example/watch?v=goodsong001", "https://evil.example/?u=youtube.com/watch?v=goodsong001", "https://www.youtube.com/watch?v=--exec=ls x", "file:///etc/passwd", "--help", "", "https://user@evil.example/youtu.be/goodsong001"):
            self.assertFalse(library.youtube_link(text), text)

    def test_song_and_playlist(self):
        song = library.youtube_look("https://youtu.be/goodsong003")["song"]
        self.assertEqual((song["name"], song["subtitle"], song["durationMs"]), ("Song 3", "Band 3", 5000))
        # With a quality, the same question also brings the sound; and only what is needed to fetch it.
        self.assertNotIn("stream", library.youtube_look("https://youtu.be/goodsong003"))
        found = library.youtube_look("https://youtu.be/goodsong003", "best")
        self.assertEqual((found["song"], found["stream"]["agent"], sorted(found["stream"])), (song, "test", ["agent", "url"]))
        copy = library.create(self.base, "Mine (mixed)", [song], "mixed", "spotify:playlist:abc")
        self.assertEqual((copy["sourceUrl"], copy["externalUrl"]), ("spotify:playlist:abc", ""))
        library.delete(self.base, copy["id"])
        both = library.youtube_look("https://www.youtube.com/watch?v=goodsong002&list=PLabc123456")
        self.assertEqual((len(both["tracks"]), both["song"]["uri"], both["total"]), (4, "yt:goodsong002", 5))
        self.assertNotIn("\n", both["title"])
        # A song in a list that is gone is still a song.
        self.assertEqual(library.youtube_look("https://www.youtube.com/watch?v=goodsong002&list=PLgone12345")["kind"], "song")
        made = library.youtube_import(self.base, "https://www.youtube.com/playlist?list=PLabc123456")
        self.assertEqual((made["mix"], made["total"]), ("youtube", 4))
        library.replace(self.base, made["id"], [])
        self.assertEqual(library.youtube_again(self.base, made["id"])["total"], 4)
        self.assertEqual([one["uri"] for one in library.youtube_search("x; $(reboot)")], ["yt:goodsong001", "yt:goodsong002", "yt:goodsong003"])

    def test_trouble(self):
        for mode, words in (("offline", "cannot be reached"), ("junk", "no answer that can be read"), ("robot", "Try again later")):
            self.mode(mode)
            for act in (lambda: library.youtube_look("https://youtu.be/goodsong001"), lambda: library.youtube_search("x"), lambda: library.youtube_import(self.base, "https://www.youtube.com/playlist?list=PLabc123456")):
                with self.assertRaises(library.LibraryError) as said: act()
                self.assertIn(words, str(said.exception))
        self.mode("")
        with self.assertRaises(library.LibraryError): library.youtube_look("https://youtu.be/gone0000001")
        self.assertEqual(library.playlists(self.base), [])
        kept, os.environ["PATH"] = os.environ["PATH"], "/nowhere"
        try:
            with self.assertRaisesRegex(library.LibraryError, "not installed"): library.youtube_search("x")
        finally: os.environ["PATH"] = kept

    def test_serve(self):
        """The talk with the player: quick questions are answered while YouTube is slow."""
        self.mode("slow")
        talk = subprocess.Popen([sys.executable, "-I", ROOT + "/scripts/omamp-library.py", "serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        for line in ('{"do":"yt-look","n":1,"url":"https://youtu.be/goodsong001"}', "junk", "[]", '{"do":"no such","n":2}', '{"do":"playlist","n":3,"id":"9"}', '{"do":"state","n":4}'): talk.stdin.write(line + "\n")
        talk.stdin.flush()
        said = [json.loads(talk.stdout.readline()) for _ in range(4)]
        self.assertEqual([(one["n"], one["ok"]) for one in said], [(2, False), (3, False), (4, True), (1, True)])
        talk.stdin.close()
        self.assertEqual(talk.wait(5), 0)
        talk.stdout.close()


class Command(Case):
    def setUp(self):
        super().setUp()
        self.shell = self.dir + "/shell"
        with open(self.shell, "w") as file: file.write(SHELL)
        os.chmod(self.shell, 0o755)

    def run_(self, *args, code=0, given=""):
        done = subprocess.run([COMMAND, *args, "--db", self.dir + "/history.db", "--json"], capture_output=True, text=True, input=given, env=dict(os.environ, OMAMP_SHELL=self.shell))
        self.assertEqual(done.returncode, code, done.stdout + done.stderr)
        return json.loads(done.stdout)

    def asked(self):
        with open(self.dir + "/asked") as file: return [json.loads(line) for line in file]

    def test_local(self):
        self.assertIn("music folder", self.run_("local", "scan", code=1)["error"])
        self.assertEqual(self.run_("local", "scan", self.music)["count"], 9)
        self.assertEqual((len(self.run_("local", "list", "--limit", "4")["tracks"]), self.run_("local", "list")["total"]), (4, 9))
        self.assertIn(["control", "library", ""], self.asked())
        found = self.run_("search", "neon", "--source", "all")
        self.assertEqual(([one["source"] for one in found["tracks"]], list(found["problems"])), (["local"] * 3 + ["youtube"] * 3, ["spotify"]))
        self.run_("search", "neon", "--source", "spotify", code=1)

    def test_scan_cli_progress(self):
        self.assertEqual(self.run_("local", "scan", self.music)["count"], 9)
        # JSON stays JSON: no progress heading on stdout or stderr.
        again = subprocess.run([COMMAND, "local", "scan", "--db", self.dir + "/history.db", "--json"], capture_output=True, text=True, env=dict(os.environ, OMAMP_SHELL=self.shell))
        self.assertEqual(again.returncode, 0, again.stderr)
        self.assertEqual(json.loads(again.stdout)["count"], 9)
        self.assertNotIn("Scanning music", again.stdout + again.stderr)
        # A pipe is not a terminal, so the plain summary is the only output.
        plain = subprocess.run([COMMAND, "local", "scan", "--db", self.dir + "/history.db"], capture_output=True, text=True, env=dict(os.environ, OMAMP_SHELL=self.shell))
        self.assertEqual(plain.returncode, 0, plain.stderr)
        self.assertIn("songs", plain.stdout)
        self.assertEqual(plain.stderr, "")
        drawn, out = self.scan_on_terminal(self.music)
        self.assertIn("Scanning music", drawn)
        self.assertIn("Finding music", drawn)
        self.assertRegex(drawn, r"\d+%")
        self.assertIn(" / ", drawn)
        self.assertIn("songs", out)
        self.assertNotIn("Scanning music", out)

    def test_scan_progress_line(self):
        class Sink:
            def isatty(self): return True
            def write(self, text): self.seen = getattr(self, "seen", "") + text
            def flush(self): pass
        progress = cli.ScanProgress(Sink())
        looking = progress._line("⠋", {"phase": "looking", "found": 1, "path": self.music + "/Album"}, 0)
        self.assertIn("Finding music… 1 file", looking)
        self.assertIn(self.music + "/Album", looking)
        reading = progress._line("⠋", {"phase": "reading", "done": 1800, "total": 9102, "path": "Artist/Album/track.flac"}, time.monotonic() - 10)
        self.assertIn("1,800 / 9,102", reading)
        self.assertIn("%", reading)
        self.assertIn("ETA", reading)
        self.assertIn("[", reading)
        dirty = progress._line("⠋", {"phase": "reading", "done": 1, "total": 2, "path": "bad\x1b[31mname.mp3"}, time.monotonic() - 1)
        self.assertNotIn("\x1b", dirty)
        self.assertIn("bad?[31mname.mp3", dirty)
        kept = shutil.get_terminal_size
        try:
            shutil.get_terminal_size = lambda fallback=(80, 20): os.terminal_size((40, 20))
            short = progress._line("⠋", {"phase": "reading", "done": 12, "total": 900, "path": "/mnt/nas/" + "very-long-folder/" * 8 + "song.flac"}, time.monotonic() - 5)
        finally:
            shutil.get_terminal_size = kept
        self.assertLessEqual(len(short), 39)
        self.assertNotIn("\n", short)

    def scan_on_terminal(self, folder):
        master, slave = pty.openpty()
        shown = subprocess.Popen([COMMAND, "local", "scan", folder, "--db", self.dir + "/history.db"], stdout=subprocess.PIPE, stderr=slave, text=True, env=dict(os.environ, OMAMP_SHELL=self.shell, TERM="xterm"))
        os.close(slave)
        drawn = b""
        deadline = time.time() + 20
        while time.time() < deadline:
            ready, _, _ = select.select([master], [], [], 0.2)
            if ready:
                try:
                    chunk = os.read(master, 4096)
                except OSError:
                    break
                if not chunk:
                    break
                drawn += chunk
            elif shown.poll() is not None:
                break
        out, _ = shown.communicate(timeout=10)
        os.close(master)
        self.assertEqual(shown.returncode, 0, out)
        return drawn.decode("utf-8", "replace"), out

    def test_play_and_queue(self):
        self.assertEqual(self.run_("play", self.music + "/Neon/01 First.flac")["songs"], 3)
        self.run_("play", "https://youtu.be/goodsong001"); self.run_("play", "local")
        self.run_("queue", self.music + "/Neon", "yt:goodsong001")
        self.assertEqual([one[:2] for one in self.asked() if one[0] == "bring"], [["bring", "play"]] * 3 + [["bring", "queue"]])
        self.assertEqual(json.loads([one for one in self.asked() if one[0] == "bring"][3][2])["items"], [library.uri_of(self.music + "/Neon"), "yt:goodsong001"])
        self.run_("play", self.music + "/nothing.mp3", code=1)
        open(self.dir + "/own", "w").close()
        self.assertEqual(self.run_("queue")["queue"][0]["source"], "youtube")
        # A queue the player keeps takes Spotify's songs the same way.
        self.run_("queue", "spotify:track:" + "x" * 22)
        self.assertEqual(self.asked()[-2][:2], ["bring", "queue"])

    def test_playlists(self):
        made = self.run_("playlist", "create", "Mine", "--mixed", self.music + "/Neon", "https://youtu.be/goodsong004")
        self.assertEqual((made["added"], made["playlist"]["kind"]), (4, "mixed"))
        self.assertEqual(self.run_("playlist", "add", "mine", "yt:goodsong005")["playlist"]["tracks"], 5)
        self.assertEqual([one["source"] for one in self.run_("playlist", "tracks", "Mine")["tracks"]], ["local"] * 3 + ["youtube"] * 2)
        self.assertEqual(self.run_("yt", "import", "https://www.youtube.com/playlist?list=PLabc123456", "--name", "Tube")["playlist"]["tracks"], 4)
        self.assertEqual([one["name"] for one in self.run_("playlists")["mixed"]].count("Tube"), 1)
        self.assertEqual(self.run_("playlist", "export", "Mine", self.dir + "/mine.m3u8")["songs"], 5)
        self.assertEqual(len(self.run_("yt", "search", "x", "--limit", "2")["tracks"]), 2)
        self.assertIn("dry_run", self.run_("playlist", "create", "Never", "--mixed", "--dry-run"))
        # Songs of a list another command printed, names and all, without asking anybody.
        self.assertEqual(self.run_("playlist", "create", "Again", "--mixed", "--from-stdin", given=json.dumps(self.run_("playlist", "tracks", "Mine")))["added"], 5)


if __name__ == "__main__":
    unittest.main()
