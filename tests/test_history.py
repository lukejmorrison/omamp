#!/usr/bin/env python3
"""scripts/oma-history.py and scripts/omamp, with a made-up Omarchy shell and a history of their own."""
import importlib.util, json, os, random, sqlite3, subprocess, sys, tempfile, time, unittest
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("oma_history", ROOT + "/scripts/oma-history.py")
history = importlib.util.module_from_spec(spec)
spec.loader.exec_module(history)

# Answers as the player's bridge does; what it was asked is kept in a file.
SHELL = r'''#!/usr/bin/env python3
import json, os, sys, time
home = os.path.dirname(os.path.abspath(__file__)); target, function, *args = sys.argv[1:]
with open(home + "/asked", "a") as log: log.write(json.dumps([function] + args) + "\n")
assert target == "itskaitou.omamp.music"
mode = open(home + "/mode").read() if os.path.exists(home + "/mode") else ""
if mode == "off": print("omarchy-shell is not running", file=sys.stderr); sys.exit(1)
if mode == "old": print("Target not found.", file=sys.stderr); sys.exit(1)
if mode == "junk": print("<html>"); sys.exit(0)
def track(i): return {"type": "track", "id": "t%d" % i, "uri": "spotify:track:t%d" % i, "name": "Song %d" % i, "artists": [{"name": "Band"}], "album": {"name": "LP"}, "duration_ms": 200000}
def answer(method, path, query, body):
    start = (query or {}).get("offset", 0); end = start + (query or {}).get("limit", 50)
    def page(all, wrap=lambda one: one): return {"items": [wrap(one) for one in all[start:end]], "next": "more" if end < len(all) else None, "total": len(all)}
    if path == "/me/playlists" and method == "GET": return page([{"id": "p%d" % i, "name": ["Night", "night drive", "Same", "Same"][i % 4] if i < 4 else "List %d" % i, "uri": "spotify:playlist:p%d" % i, "items": {"total": 3}} for i in range(70)])
    if path == "/me/playlists": return dict(body, id="new", uri="spotify:playlist:new")
    if path == "/me/tracks":
        items = [track(100 + i) for i in range(180)] if mode == "manyliked" else [track(5), track(6)]
        return page(items, lambda one: {"track": one, "added_at": "2026-12-29T00:00:00Z"})
    if path == "/search":
        q = (query or {}).get("q") or ""
        if q.startswith("q") and q[1:].isdigit():
            n = int(q[1:])
            return {"tracks": page([track(n * 10 + j) for j in range(3)] + [track(999)])}
        return {"tracks": page([track(i) for i in range(30)])}
    if path == "/playlists/p1/items" and method == "GET": return page([track(i) for i in range(120)], lambda one: {"item": one if one["id"] != "t3" else None})
    if path == "/playlists/p5/items" and method == "GET": return {"items": [{"item": track(1)}], "next": "for ever", "total": 9999999}
    if path.endswith("/items") and mode == "full" and int(body["uris"][0].split("t")[-1]) >= 100: return "error"
    if path.endswith("/items"): return {"snapshot_id": "s"}
    if path == "/tracks/" + "x" * 22: return dict(track(77), id="x" * 22)
    if path == "/me/player" and method == "GET": return {"device": {"id": "dev1", "is_active": True, "name": "Desk"}}
    if path == "/me/player/queue" and method == "GET": return {"currently_playing": track(1), "queue": [track(2), track(3)]}
    if path == "/me/player/queue" and method == "POST": return {} if mode != "qfail" or (query or {}).get("uri") != "spotify:track:t2" else "error"
    if path == "/me/player/recently-played" and method == "GET": return "501" if mode == "native501" else {"items": [{"track": track(i), "played_at": "2026-12-29T10:0%d:00Z" % i, "context": {"uri": "spotify:playlist:p1"}} for i in range(1, min(6, (query or {}).get("limit", 5) + 1))]}
    return "error"
if function == "status": print(json.dumps({"connected": True, "playing": True, "trackId": "t1", "title": "Song 1", "artist": "Band", "album": "LP", "positionSeconds": 61, "lengthSeconds": 200, "volume": 50, "shuffle": False, "repeat": "off", "device": "Desk", "userId": "me"}))
elif function == "control": print("ok" if args[1] != "77" else "error: seek takes seconds")
elif function == "apiStart":
    said = answer(args[0], args[1], json.loads(args[2] or "null"), json.loads(args[3] or "null"))
    bad = said in ("error", "501")
    err = "501 Not Implemented: unavailable through native sign-in" if said == "501" else "Spotify said no" if said == "error" else ""
    jid = "j%d%d" % (os.getpid(), time.time_ns() % 10000000)
    open(home + "/job-" + jid, "w").write(json.dumps({"done": True, "ok": not bad, "data": None if bad else said, "error": err})); print(jid)
elif function == "apiPoll": print(open(home + "/job-" + args[0]).read())
'''


def play(name="a", listened=200000, duration=200000, **more):
    return dict(dict(track_id=name, title="Song " + name, artist="Band", duration_ms=duration, listened_ms=listened, started_at=1798000000, ended_at=1798000200), **more)


class Rules(unittest.TestCase):
    def test_what_counts(self):
        for listened, duration, kind in ((29999, 200000, "partial"), (30000, 200000, "completed"), (20000, 40000, "completed"), (19999, 40000, "partial"), (1999, 200000, "ignored"), (2000, 200000, "skipped"),
                                         (19999, 200000, "skipped"), (20000, 200000, "partial"), (13999, 40000, "skipped"), (14000, 40000, "partial"), (29999, 0, "partial"), (30000, 0, "completed"), (5000, 0, "skipped"),
                                         (1000, 2000, "completed"), (0, 1, "ignored"), (0, 0, "ignored"), (-5, 200000, "ignored"), ("x", None, "ignored"), (float("nan"), 5, "ignored"), (float("inf"), 5, "ignored")):
            self.assertEqual(history.classify(listened, duration), kind, (listened, duration))

    def test_more_listening_never_counts_less(self):
        order = ["ignored", "skipped", "partial", "completed"]
        for duration in (0, 1, 3000, 5714, 9000, 40000, 58000, 200000, 4000000):
            ranks = [order.index(history.classify(at, duration)) for at in range(0, 40000, 250)]
            self.assertEqual(ranks, sorted(ranks), duration)

    def test_same_song(self):
        same = [("Queen", "Bohemian Rhapsody"), ("Queen", "Bohemian Rhapsody - Remastered 2011"), ("QUEEN", "Bohemian  Rhapsody (2011 Remaster)"), ("Queen, Guest", "Bohemian Rhapsody [Digitally Remastered 2011]"), ("Queen", "Bohemian Rhapsody (feat. Guest)")]
        self.assertEqual({history.norm_key(*one) for one in same}, {"queen|bohemian rhapsody"})
        for other in ("Bohemian Rhapsody - Live", "Bohemian Rhapsody (Remix)", "Rhapsody"):
            self.assertNotEqual(history.norm_key("Queen", other), "queen|bohemian rhapsody")
        self.assertEqual(history.norm_key("A", "Don\u2019t"), history.norm_key("a", "Don't"))
        self.assertNotEqual(history.norm_key("山下達郎", "真夜中のドア"), history.norm_key("山下達郎", "夏への扉"))
        self.assertEqual((history.norm_key("", "x"), history.norm_key("x", "")), ("", ""))
        self.assertNotEqual(history.norm_key("X", "???"), history.norm_key("X", "!!!"))

    def test_since(self):
        self.assertEqual([history.since(one, 10 ** 9) for one in ("all", "7d", "24h")], [0, 10 ** 9 - 604800, 10 ** 9 - 86400])
        for bad in ("7", "d", "-1d", "7d; drop"):
            self.assertRaises(history.HistoryError, history.since, bad)


class Store(unittest.TestCase):
    def setUp(self):
        self.room = tempfile.TemporaryDirectory()
        self.path = self.room.name + "/deep/history.db"
        self.base = history.connect(self.path)

    def tearDown(self):
        self.base.close()
        self.room.cleanup()

    def row(self, name="a"):
        return history.track(self.base, name)

    def test_shape(self):
        self.assertEqual(self.base.execute("PRAGMA journal_mode").fetchone()[0], "wal")
        self.assertEqual((self.base.execute("PRAGMA foreign_keys").fetchone()[0], self.base.execute("PRAGMA busy_timeout").fetchone()[0]), (1, 5000))
        self.assertEqual(os.stat(self.path).st_mode & 0o777, 0o600)
        self.assertRaises(sqlite3.IntegrityError, self.base.execute, "INSERT INTO plays(track_id, started_at, ended_at, listened_ms, duration_ms, completed, skipped) VALUES('nobody',1,1,1,1,1,0)")

    def test_told_again_is_one_play(self):
        for listened in (30000, 30000, 200000, 200000, 30000):
            history.record(self.base, play(listened=listened, event_key="k"))
        row = self.row()
        self.assertEqual((row["play_count"], row["skip_count"], row["total_listened_ms"], len(row["plays"])), (1, 0, 200000, 1))

    def test_a_skip_that_became_a_play(self):
        history.record(self.base, play(listened=5000, event_key="k"))
        self.assertEqual((self.row()["play_count"], self.row()["skip_count"]), (0, 1))
        history.record(self.base, play(listened=60000, event_key="k"))
        self.assertEqual((self.row()["play_count"], self.row()["skip_count"], self.row()["total_listened_ms"]), (1, 0, 60000))

    def test_a_key_belongs_to_one_song(self):
        history.record(self.base, play(event_key="k"))
        self.assertRaises(history.HistoryError, history.record, self.base, play("b", event_key="k"))
        self.assertIsNone(self.row("b"))

    def test_names_are_not_lost(self):
        history.record(self.base, play(event_key="1"))
        history.record(self.base, dict(track_id="a", listened_ms=200000, event_key="2"))
        self.assertEqual((self.row()["title"], self.row()["duration_ms"]), ("Song a", 200000))
        self.assertRaises(history.HistoryError, history.record, self.base, dict(track_id="../x", listened_ms=99999))

    def test_stars_and_notes(self):
        history.rate(self.base, play(), 5, "it's; DROP TABLE tracks")
        self.assertEqual((self.row()["rating"], self.row()["notes"], self.row()["play_count"]), (5, "it's; DROP TABLE tracks", 0))
        for bad in (6, -1, "x", 2.5, True):
            self.assertRaises(history.HistoryError, history.rate, self.base, play(), bad)
        self.assertEqual(history.rate(self.base, play(), 0)["rating"], 0)

    def test_not_heard_yet(self):
        history.record(self.base, play(event_key="1", title="Love (2011 Remaster)", artist="Band, Guest"))
        songs = ["a", {"id": "a"}, {"track_id": "zz", "title": "Love", "artist": "Band"}, {"track_id": "b", "title": "Other", "artist": "Band"}, {"track": {"id": "c", "name": "other", "artists": [{"name": "band"}]}},
                 {"id": "d", "name": "New", "artists": [{"name": "Band"}]}, {}, None, 5]
        self.assertEqual([history.names(one)[0] for one in history.unheard(self.base, songs)], ["b", "d"])
        self.assertEqual(history.unheard(self.base, songs, [{"id": "d", "name": "New", "artists": [{"name": "Band"}]}]), [songs[3]])

    def test_lists(self):
        now = 1798000200
        for at, (name, plays) in enumerate((("a", 5), ("b", 2), ("c", 9))):
            for n in range(plays):
                history.record(self.base, play(name, started_at=now - (90 - 40 * at) * 86400 + n * 1000, ended_at=now - (90 - 40 * at) * 86400 + n * 1000 + 200, event_key="%s%d" % (name, n)))
        history.record(self.base, play("d", listened=3000, event_key="d"))
        history.rate(self.base, play("b"), 5)
        def ids(name): return [one["track_id"] for one in history.smart(self.base, name, 9, now)]
        self.assertEqual([ids(one) for one in ("most-played", "recently-played", "five-star", "most-skipped", "forgotten-favorites")], [["c", "a", "b"], ["c", "b", "a"], ["b"], ["d"], ["b", "a"]])
        self.assertEqual([one["track_id"] for one in history.stats(self.base, start=now - 60 * 86400)["top"]], ["c", "b"])
        self.assertEqual(history.stats(self.base, artist="100%")["total"]["plays"], 0)
        self.assertEqual(history.stats(self.base, 0, 0, 0)["top"], [])

    def test_counts_are_the_sum_of_the_plays(self):
        dice = random.Random(4)
        for _ in range(600):
            history.record(self.base, play("t%d" % dice.randrange(12), listened=dice.choice([0, 1500, 2500, 15000, 25000, 40000, 200000]), duration=dice.choice([0, 1, 30000, 200000]), event_key=None if dice.random() < .1 else "", started_at=1798000000 + dice.randrange(400)) if dice.random() < .5
                           else play("t%d" % (dice.randrange(12)), listened=dice.randrange(60000), event_key="") )
        self.check_sums()

    def check_sums(self):
        for row in self.base.execute("""SELECT t.track_id, play_count, skip_count, total_listened_ms, COALESCE(SUM(completed),0), COALESCE(SUM(skipped),0), COALESCE(SUM(listened_ms),0), MAX(completed+skipped)
          FROM tracks t LEFT JOIN plays p USING(track_id) GROUP BY t.track_id"""):
            self.assertEqual(tuple(row)[1:4], tuple(row)[4:7])
            self.assertLessEqual(row[7] or 0, 1)
        self.assertEqual(self.base.execute("PRAGMA integrity_check").fetchone()[0], "ok")

    def test_many_at_once(self):
        # Ten programs, each with songs of its own and some that all of them tell.
        path = self.room.name + "/fresh/history.db"
        def one(n):
            events = [play("t%d" % (i % 7), event_key="%s-%d" % ("all" if i % 3 == 0 else n, i)) for i in range(30)]
            return subprocess.run([sys.executable, "-I", ROOT + "/scripts/oma-history.py", "--db", path, "record", "--events", json.dumps(events)], capture_output=True, text=True)
        with ThreadPoolExecutor(10) as pool:
            for done in pool.map(one, range(10)):
                self.assertEqual((done.returncode, done.stderr), (0, ""))
        self.base.close()
        self.base = history.connect(path)
        self.assertEqual(self.base.execute("SELECT COUNT(*) FROM plays").fetchone()[0], 10 + 10 * 20)
        self.check_sums()

    def test_one_bad_line_does_not_take_the_rest(self):
        done = subprocess.run([sys.executable, "-I", ROOT + "/scripts/oma-history.py", "--db", self.path, "record", "--events", json.dumps([play(event_key="1"), {"track_id": "no way", "listened_ms": 90000}, None, play(event_key="2")])], capture_output=True, text=True)
        self.assertEqual((done.returncode, self.row()["play_count"]), (0, 2))

    def test_broken_file(self):
        path = self.room.name + "/broken.db"
        with open(path, "w") as file:
            file.write("not a history" * 200)
        done = subprocess.run([sys.executable, "-I", ROOT + "/scripts/oma-history.py", "--db", path, "shelf"], capture_output=True, text=True)
        self.assertEqual(done.returncode, 1)
        self.assertNotIn("Traceback", done.stderr)
        with open(path) as file:
            self.assertTrue(file.read().startswith("not a history"))


class Command(unittest.TestCase):
    def setUp(self):
        self.room = tempfile.TemporaryDirectory()
        self.shell = self.room.name + "/omarchy-shell"
        with open(self.shell, "w") as file:
            file.write(SHELL)
        os.chmod(self.shell, 0o755)
        self.db = self.room.name + "/h.db"

    def tearDown(self):
        self.room.cleanup()

    def run_(self, *args, given=None, code=0):
        done = subprocess.run([ROOT + "/scripts/omamp", "--db", self.db, *args], capture_output=True, text=True, input=given, env=dict(os.environ, OMAMP_SHELL=self.shell))
        self.assertNotIn("Traceback", done.stderr)
        self.assertEqual(done.returncode, code, done.stdout + done.stderr)
        return done.stdout

    def json(self, *args, **more):
        return json.loads(self.run_(*args, "--json", **more))

    def asked(self):
        with open(self.room.name + "/asked") as file:
            return [json.loads(line) for line in file]

    def posts(self):
        return [one for one in self.asked() if one[:2] == ["apiStart", "POST"]]

    def mode(self, text):
        with open(self.room.name + "/mode", "w") as file:
            file.write(text)

    def test_history_commands(self):
        for n in range(3):
            self.run_("record", "--track-id", "t1", "--title", "Song 1", "--artist", "Band", "--duration-ms", "200000", "--listened-ms", "200000", "--event-key", str(n))
        self.assertEqual(self.json("stats", "--top", "5")["top"][0]["play_count"], 3)
        self.assertEqual(self.json("track", "song 1", "--rate", "5", "--note", "yes")["rating"], 5)
        self.assertEqual(self.json("smart", "five-star")["tracks"][0]["notes"], "yes")
        self.assertEqual(self.json("status")["playCount"], 3)
        self.assertEqual(self.json("db-path"), {"path": self.db, "exists": True})
        self.assertIn("Song 1", self.run_("stats"))
        self.run_("track", "nothing like it", code=1)
        self.assertEqual(self.json("track", "spotify:track:" + "x" * 22, "--rate", "4")["title"], "Song 77")
        self.run_("track", "t1", "--rate", "6", code=2)

    def test_control(self):
        for args in (["pause"], ["seek", "30"], ["volume", "40"], ["shuffle", "on"], ["repeat", "context"], ["next"], ["prev"], ["toggle"], ["play"], ["play", "spotify:playlist:p1"]):
            self.run_(*args)
        self.assertEqual([one[1:] for one in self.asked()], [["pause", ""], ["seek", "30"], ["volume", "40"], ["shuffle", "on"], ["repeat", "context"], ["next", ""], ["prev", ""], ["toggle", ""], ["play", ""], ["playUri", "spotify:playlist:p1"]])
        for args in (["volume", "101"], ["volume", "-5"], ["seek", "nan"], ["seek", "77"], ["play", "file:///etc/passwd"], ["queue", "word"]):
            self.assertNotEqual(subprocess.run([ROOT + "/scripts/omamp", *args], capture_output=True, env=dict(os.environ, OMAMP_SHELL=self.shell, XDG_STATE_HOME=self.room.name)).returncode, 0, args)

    def test_queue_and_recent(self):
        # Read live queue (no URIs)
        q = self.json("queue")
        self.assertEqual(q["currently_playing"]["track_id"], "t1")
        self.assertEqual([x["track_id"] for x in q["queue"]], ["t2", "t3"])
        # Dry-run queue
        dry = self.json("queue", "spotify:track:t1", "https://open.spotify.com/track/t2?si=x", "--dry-run")
        self.assertEqual(dry, {"dry_run": True, "would_queue": ["spotify:track:t1", "spotify:track:t2"]})
        self.assertEqual(self.posts(), [])
        # Sequential confirmed queue preserving order and deduping
        res = self.json("queue", "spotify:track:t1", "https://open.spotify.com/track/t2?si=x", "spotify:track:t1")
        self.assertEqual(res["queued"], ["spotify:track:t1", "spotify:track:t2"])
        posted_uris = [json.loads(p[3])["uri"] for p in self.posts() if p[2] == "/me/player/queue"]
        self.assertEqual(posted_uris, ["spotify:track:t1", "spotify:track:t2"])
        # Pipe JSON list via --from-stdin
        piped = self.json("queue", "--from-stdin", given=json.dumps({"tracks": [{"uri": "spotify:track:t9"}, {"uri": "spotify:track:t8"}]}))
        self.assertEqual(piped["queued"], ["spotify:track:t9", "spotify:track:t8"])
        # Empty --from-stdin / --dry-run must error rather than silently reading queue
        self.assertIn("No songs", self.json("queue", "--from-stdin", given="   \n", code=1)["error"])
        self.assertIn("No songs", self.json("queue", "--dry-run", code=1)["error"])
        # 50-track ordered batch stress check
        batch = ["spotify:track:s%02d" % i for i in range(50)]
        before = len(self.posts())
        big = self.json("queue", "--from-stdin", given="\n".join(batch))
        self.assertEqual(big["queued"], batch)
        posted_batch = [json.loads(p[3])["uri"] for p in self.posts()[before:] if p[2] == "/me/player/queue"]
        self.assertEqual(posted_batch, batch)
        # Partial failure reports how many succeeded
        self.mode("qfail")
        err = self.json("queue", "spotify:track:t1", "spotify:track:t2", code=1)
        self.assertIn("1 of 2 songs were queued", err["error"])
        self.mode("")
        # Cross-device recently-played
        rec = self.json("recent", "--limit", "3")
        self.assertEqual(rec["source"], "spotify")
        self.assertEqual([x["track_id"] for x in rec["tracks"]], ["t1", "t2", "t3"])
        self.assertTrue(rec["tracks"][0]["played_at"].startswith("2026-12-29"))
        # Native sign-in 501 fallback: local SQLite history + newest Liked Songs
        self.run_("record", "--track-id", "t1", "--title", "Song 1", "--artist", "Band", "--duration-ms", "200000", "--listened-ms", "200000", "--event-key", "r1")
        self.mode("native501")
        rec2 = self.json("recent", "--limit", "5")
        self.assertEqual(rec2["source"], "local+liked")
        self.assertEqual([x["track_id"] for x in rec2["tracks"]], ["t1", "t5", "t6"])
        self.mode("")

    def test_playlists(self):
        self.assertEqual(len(self.json("playlists")["playlists"]), 70)
        self.assertEqual(len(self.json("playlist", "tracks", "night drive")["tracks"]), 119)

        self.assertIn("Several", self.json("playlist", "tracks", "Same", code=1)["error"])
        self.assertEqual(len(self.json("playlist", "tracks", "List 5")["tracks"]), 1)
        self.assertEqual(len(self.json("search", "x", "--limit", "25")["tracks"]), 25)

    def test_dry_run_makes_nothing(self):
        found = self.json("playlist", "create", "Night", "--tracks", "spotify:track:t1,spotify:track:t1,spotify:track:t2", "--dry-run")
        self.assertEqual((found["uris"], found["would_create"]["public"]), (["spotify:track:t1", "spotify:track:t2"], False))
        self.run_("playlist", "add", "p1", "spotify:track:t1", "--dry-run")
        self.assertFalse(os.path.exists(self.room.name + "/asked") and self.posts())

    def test_create(self):
        songs = json.dumps([{"track_id": "t%d" % i} for i in range(230)])
        self.assertEqual(self.json("playlist", "create", "Night", "--from-stdin", "--desc", "d", given=songs)["added"], 230)
        made = self.posts()
        self.assertEqual(json.loads(made[0][4]), {"name": "Night", "public": False, "description": "d"})
        self.assertEqual([len(json.loads(one[4])["uris"]) for one in made[1:]], [100, 100, 30])
        self.mode("full")
        self.assertIn("100 of 230", self.json("playlist", "create", "Night", "--from-stdin", given=songs, code=1)["error"])
        self.run_("playlist", "create", "Night", "--from-stdin", given="[{}]", code=1)
        self.run_("playlist", "create", " ", code=1)

    def test_unheard(self):
        for name in ("t1", "t2"):
            self.run_("record", "--track-id", name, "--title", "Song " + name[1:], "--artist", "Band", "--duration-ms", "200000", "--listened-ms", "200000")
        songs = self.run_("playlist", "tracks", "p1", "--json")
        found = self.json("unheard", "--tracks-json", "-", given=songs)
        self.assertEqual((found["candidates"], found["heard"]), (119, 2))
        self.assertEqual(self.json("unheard", "--tracks-json", "-", "--include-saved", given=songs)["heard"], 4)
        self.assertEqual(self.json("unheard", "--playlist", "p1")["heard"], 2)
        self.assertEqual(self.json("unheard", "--tracks-json", "-", given="[]")["unheard"], [])
        self.run_("unheard", "--tracks-json", "-", given="{nope", code=1)
        self.run_("unheard", "--tracks-json", "/nowhere", code=1)
        self.run_("unheard", code=1)

    def test_vibe_batch_search_and_cache(self):
        # 1. Parallel batch search (16 queries at once, dedupes shared t999 across all 16)
        qs = ["q%d" % i for i in range(1, 17)]
        res = self.json("search", *qs, "--limit", "4")
        self.assertEqual(res["queries"], qs)
        self.assertEqual(len(res["by_query"]), 16)
        # 16 * 3 unique + 1 shared t999 = 49 deduped tracks
        self.assertEqual(len(res["tracks"]), 49)
        self.assertEqual([t["track_id"] for t in res["by_query"]["q1"]], ["t10", "t11", "t12", "t999"])
        # --from-stdin batch search + empty guard
        piped = self.json("search", "--from-stdin", "--limit", "2", given="q1\nq2\n")
        self.assertEqual([t["track_id"] for t in piped["tracks"]], ["t10", "t11", "t20", "t21"])
        self.assertIn("at least one", self.json("search", "--from-stdin", given="  \n", code=1)["error"])
        # 2. One-shot vibe under native501 caches the 501 so next vibe/recent skips /me/player/recently-played
        self.run_("record", "--track-id", "t1", "--title", "Song 1", "--artist", "Band", "--duration-ms", "200000", "--listened-ms", "200000", "--event-key", "v1")
        self.mode("native501")
        v1 = self.json("vibe", "--limit", "5")
        self.assertEqual(v1["status"]["trackId"], "t1")
        self.assertEqual(v1["status"]["playCount"], 1)
        self.assertEqual([x["track_id"] for x in v1["queue"]["queue"]], ["t2", "t3"])
        self.assertEqual(v1["recent"]["source"], "local+liked")
        self.assertEqual(v1["stats"]["total"]["plays"], 1)
        before = len(self.asked())
        v2 = self.json("vibe", "--limit", "5")
        self.assertEqual(v2["recent"]["source"], "local+liked")
        recent_calls = [a for a in self.asked()[before:] if len(a) > 2 and a[2] == "/me/player/recently-played"]
        self.assertEqual(recent_calls, [])
        # --refresh bypasses 501 cache and re-checks Spotify
        before = len(self.asked())
        self.json("recent", "--limit", "5", "--refresh")
        recent_calls = [a for a in self.asked()[before:] if len(a) > 2 and a[2] == "/me/player/recently-played"]
        self.assertEqual(len(recent_calls), 1)
        # 3. Parallel multi-page Liked Songs fetch (180 tracks = 4 pages) + warm cache hit (0 /me/tracks calls)
        self.mode("manyliked")
        candidates = json.dumps({"tracks": [{"track_id": "t%d" % i, "title": "Song %d" % i, "artist": "Band"} for i in range(95, 110)]})
        u1 = self.json("unheard", "--tracks-json", "-", "--include-saved", given=candidates)
        self.assertEqual((u1["candidates"], u1["heard"], len(u1["unheard"])), (15, 10, 5))
        before = len(self.asked())
        u2 = self.json("unheard", "--tracks-json", "-", "--include-saved", given=candidates)
        self.assertEqual(u2["heard"], 10)
        liked_calls = [a for a in self.asked()[before:] if len(a) > 2 and a[2] == "/me/tracks"]
        self.assertEqual(liked_calls, [])
        # --refresh-saved forces fresh fetch
        before = len(self.asked())
        self.json("unheard", "--tracks-json", "-", "--include-saved", "--refresh-saved", given=candidates)
        liked_calls = [a for a in self.asked()[before:] if len(a) > 2 and a[2] == "/me/tracks"]
        self.assertEqual(len(liked_calls), 4)
        self.mode("")

    def test_player_away(self):
        for mode, word in (("off", "not running"), ("old", "too old"), ("junk", "cannot be read")):
            self.mode(mode)
            self.assertIn(word, self.json("status", code=1)["error"])
        self.assertEqual(self.json("stats")["total"]["plays"], 0)


if __name__ == "__main__":
    unittest.main()
