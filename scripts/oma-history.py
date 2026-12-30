#!/usr/bin/env python3
"""The local play history of the player: which songs were played, skipped and rated.

One SQLite file on this computer; nothing in it is sent anywhere. The player writes to it
through `record`; `omamp` and the LIB page read it. Standard library only."""
import argparse, contextlib, json, math, os, re, sqlite3, sys, time, unicodedata

# --- names. To rename the tool, change APP_NAME here and the file name in scripts/ and the installer. ---
APP_NAME = "omamp"
DB_ENV = "OMAMP_DB"
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "omamp")
DB_PATH = os.path.join(STATE_DIR, "history.db")
VERSION = 1

SCHEMA = """
CREATE TABLE IF NOT EXISTS tracks(
  track_id TEXT PRIMARY KEY, uri TEXT, title TEXT, artist TEXT, album TEXT, duration_ms INTEGER,
  play_count INTEGER DEFAULT 0, skip_count INTEGER DEFAULT 0, total_listened_ms INTEGER DEFAULT 0,
  first_played_at INTEGER, last_played_at INTEGER,
  rating INTEGER DEFAULT 0 CHECK(rating BETWEEN 0 AND 5), notes TEXT DEFAULT '', norm_key TEXT);
CREATE TABLE IF NOT EXISTS plays(
  id INTEGER PRIMARY KEY AUTOINCREMENT, track_id TEXT NOT NULL REFERENCES tracks(track_id) ON DELETE CASCADE,
  started_at INTEGER NOT NULL, ended_at INTEGER NOT NULL, listened_ms INTEGER NOT NULL, duration_ms INTEGER NOT NULL,
  completed INTEGER NOT NULL, skipped INTEGER NOT NULL, context_uri TEXT DEFAULT '', device_name TEXT DEFAULT '',
  source TEXT DEFAULT 'winamp', event_key TEXT UNIQUE);
CREATE INDEX IF NOT EXISTS plays_track ON plays(track_id);
CREATE INDEX IF NOT EXISTS plays_started ON plays(started_at);
CREATE INDEX IF NOT EXISTS tracks_plays ON tracks(play_count DESC);
CREATE INDEX IF NOT EXISTS tracks_last ON tracks(last_played_at DESC);
CREATE INDEX IF NOT EXISTS tracks_rating ON tracks(rating DESC);
CREATE INDEX IF NOT EXISTS tracks_norm ON tracks(norm_key);
"""


class HistoryError(Exception):
    pass


# --- pure rules ---------------------------------------------------------------------------------
def classify(listened_ms, duration_ms):
    """What a stretch of listening counts as: "completed", "skipped", "partial" (kept, counted as
    neither) or "ignored" (too short to mean anything)."""
    listened, duration = whole(listened_ms), whole(duration_ms)
    enough = min(30000, int(duration * 0.5)) if duration > 0 else 30000
    if listened > 0 and listened >= enough:
        return "completed"
    if listened < 2000:
        return "ignored"
    return "skipped" if listened < (min(20000, int(duration * 0.35)) if duration > 0 else 20000) else "partial"


def whole(value, top=10 ** 12):
    """A number from anywhere as a whole one, 0 or more."""
    try:
        value = float(value)
    except (TypeError, ValueError, OverflowError):
        return 0
    return 0 if not math.isfinite(value) else max(0, min(top, int(value)))


def plain(text):
    text = unicodedata.normalize("NFKC", str(text or "")).casefold().replace("&", " and ")
    text = re.sub(r"['\u2018\u2019\u02bc`\u00b4]", "", text)
    return " ".join(re.sub(r"[\W_]+", " ", text).split())


REMASTER = r"(?:(?:19|20)\d\d\s*)?(?:digital(?:ly)?\s*)?re-?master(?:ed)?\b[^()\[\]]*"
GUEST = r"(?:feat|ft|featuring)\b\.?[^()\[\]]*"


def norm_key(artist, title):
    """The same song under another id: "Artist, Guest" + "Song (2011 Remaster)" -> "artist|song".
    Live takes, remixes and covers stay songs of their own. "" when there is no name to go by."""
    title = unicodedata.normalize("NFKC", str(title or ""))
    short = re.sub(r"[(\[]\s*(?:%s|%s)[)\]]" % (REMASTER, GUEST), " ", title, flags=re.I)
    short = re.sub(r"\s[-\u2013\u2014]\s*%s$" % REMASTER, " ", short, flags=re.I)
    short = re.sub(r"\s%s$" % GUEST, " ", short, flags=re.I)
    # The first name only: guests are listed on one release and not on the next.
    first = str(artist or "").split(",")[0]
    song = plain(short) or plain(title) or " ".join(title.casefold().split())
    who = plain(first) or plain(artist) or " ".join(str(artist or "").casefold().split())
    return who + "|" + song if who and song else ""


def seconds(value):
    """A moment in seconds since 1970; one given in milliseconds is understood."""
    value = whole(value, 10 ** 15)
    return value // 1000 if value > 10 ** 11 else value


def track_id(value):
    """The id in "spotify:track:ID", a link to a song, or the id itself; "" for anything else.
    A file ("file:///...") and a YouTube song ("yt:ID") are known by their whole address."""
    text = str(value or "").strip()
    if re.fullmatch(r"file:///[^\x00-\x20]{1,4000}|yt:[A-Za-z0-9_-]{11}", text):
        return text
    found = re.fullmatch(r"(?:spotify:track:|https?://open\.spotify\.com/(?:intl-[a-z-]+/)?track/)?([A-Za-z0-9]{1,64})(?:\?.*)?", str(value or "").strip())
    return found.group(1) if found else ""


def since(text, now=None):
    """The start of "7d", "24h", "2w", "365d" or "all" (0), in seconds since 1970."""
    text = str(text or "all").strip().lower()
    if text in ("all", "ever", "0"):
        return 0
    found = re.fullmatch(r"(\d{1,6})\s*([hdwy])", text)
    if not found:
        raise HistoryError("--since takes 24h, 7d, 30d, 365d or all, not %r" % text)
    return max(1, int((time.time() if now is None else now) - int(found.group(1)) * {"h": 3600, "d": 86400, "w": 604800, "y": 31536000}[found.group(2)]))


# --- the file --------------------------------------------------------------------------------------
def db_path(given=None):
    return os.path.abspath(os.path.expanduser(given or os.environ.get(DB_ENV) or DB_PATH))


def connect(path=None):
    path = db_path(path)
    made = not os.path.exists(path)
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        if made:
            # Yours alone from the first byte.
            os.close(os.open(path, os.O_CREAT | os.O_RDWR, 0o600))
        for left in range(60, -1, -1):
            base = sqlite3.connect(path, timeout=5, isolation_level=None)
            try:
                base.row_factory = sqlite3.Row
                base.execute("PRAGMA busy_timeout=5000")
                base.execute("PRAGMA foreign_keys=ON")
                if base.execute("PRAGMA journal_mode").fetchone()[0] != "wal":
                    base.execute("PRAGMA journal_mode=WAL")
                base.execute("PRAGMA synchronous=NORMAL")
                version = base.execute("PRAGMA user_version").fetchone()[0]
                if version > VERSION:
                    raise HistoryError("The play history was written by a newer version of this player.")
                if version < VERSION:
                    with change(base):
                        for one in SCHEMA.split(";"):
                            if one.strip():
                                base.execute(one)
                        base.execute("PRAGMA user_version=%d" % VERSION)
                return base
            except sqlite3.OperationalError as error:
                base.close()
                # Turning the journal over does not wait for its turn by itself.
                if not left or not re.search("lock|busy", str(error)):
                    raise
                time.sleep(0.05)
            except BaseException:
                base.close()
                raise
    except (OSError, sqlite3.Error) as error:
        raise HistoryError("Could not open the play history %s: %s" % (path, error))


@contextlib.contextmanager
def change(base):
    base.execute("BEGIN IMMEDIATE")
    try:
        yield
    except BaseException:
        if base.in_transaction:
            base.execute("ROLLBACK")
        raise
    base.execute("COMMIT")


def know(base, song):
    """Adds a song or fills in what is known of it; never wipes a name that is there."""
    name = track_id(song.get("track_id") or song.get("id") or song.get("uri"))
    if not name:
        raise HistoryError("That is not a song: %r" % str(song.get("track_id") or song.get("id") or song.get("uri") or "")[:80])
    title, artist, album = (str(song.get(key) or "")[:500] for key in ("title", "artist", "album"))
    base.execute("""INSERT INTO tracks(track_id, uri, title, artist, album, duration_ms, norm_key) VALUES(?,?,?,?,?,?,?)
      ON CONFLICT(track_id) DO UPDATE SET
        title=CASE WHEN excluded.title<>'' THEN excluded.title ELSE title END,
        artist=CASE WHEN excluded.artist<>'' THEN excluded.artist ELSE artist END,
        album=CASE WHEN excluded.album<>'' THEN excluded.album ELSE album END,
        duration_ms=CASE WHEN excluded.duration_ms>0 THEN excluded.duration_ms ELSE duration_ms END""",
        (name, name if ":" in name else "spotify:track:" + name, title, artist, album, whole(song.get("duration_ms")), norm_key(artist, title)))
    row = base.execute("SELECT title, artist, norm_key FROM tracks WHERE track_id=?", (name,)).fetchone()
    key = norm_key(row["artist"], row["title"])
    if key != row["norm_key"]:
        base.execute("UPDATE tracks SET norm_key=? WHERE track_id=?", (key, name))
    return name


def record(base, event):
    """One stretch of listening. The same event_key again only ever grows it, so a retry, or a
    song told once when it counts and once when it ends, is one play."""
    listened, duration = whole(event.get("listened_ms")), whole(event.get("duration_ms"))
    kind = classify(listened, duration)
    if kind == "ignored":
        return {"result": "ignored", "counted": "ignored"}
    ended = seconds(event.get("ended_at")) or int(time.time())
    started = seconds(event.get("started_at")) or max(0, ended - listened // 1000)
    ended = max(started, ended)
    with change(base):
        name = know(base, event)
        key = str(event.get("event_key") or "") or "%s:%d" % (name, started)
        old = base.execute("SELECT * FROM plays WHERE event_key=?", (key,)).fetchone()
        if old and old["track_id"] != name:
            raise HistoryError("event_key %r belongs to another song" % key)
        if old and listened <= old["listened_ms"]:
            return {"result": "known", "counted": "completed" if old["completed"] else "skipped" if old["skipped"] else "partial", "track_id": name, "event_key": key}
        if old:
            started, ended = min(started, old["started_at"]), max(ended, old["ended_at"])
            kind = "completed" if old["completed"] else kind
        done, skip = int(kind == "completed"), int(kind == "skipped")
        where = [str(event.get(one) or "")[:300] for one in ("context_uri", "device_name")] + [str(event.get("source") or "winamp")[:60]]
        if old:
            base.execute("""UPDATE plays SET started_at=?, ended_at=?, listened_ms=?, duration_ms=?, completed=?, skipped=?,
              context_uri=?, device_name=?, source=? WHERE id=?""", (started, ended, listened, duration or old["duration_ms"], done, skip,
              where[0] or old["context_uri"], where[1] or old["device_name"], where[2], old["id"]))
        else:
            base.execute("""INSERT INTO plays(track_id, started_at, ended_at, listened_ms, duration_ms, completed, skipped, context_uri, device_name, source, event_key)
              VALUES(?,?,?,?,?,?,?,?,?,?,?)""", (name, started, ended, listened, duration, done, skip, *where, key))
        was = old or {"completed": 0, "skipped": 0, "listened_ms": 0}
        base.execute("""UPDATE tracks SET play_count=play_count+?, skip_count=skip_count+?, total_listened_ms=total_listened_ms+?,
          first_played_at=MIN(COALESCE(first_played_at, ?), ?), last_played_at=MAX(COALESCE(last_played_at, 0), ?) WHERE track_id=?""",
          (done - was["completed"], skip - was["skipped"], listened - was["listened_ms"], started, started, ended, name))
    return {"result": "grown" if old else "added", "counted": kind, "track_id": name, "event_key": key}


FIELDS = "track_id, uri, title, artist, album, duration_ms, play_count, skip_count, total_listened_ms, first_played_at, last_played_at, rating, notes"
LISTS = {
    "most-played": ("play_count>0", "play_count DESC, total_listened_ms DESC, track_id"),
    "recently-played": ("play_count>0", "last_played_at DESC, track_id"),
    "five-star": ("rating=5", "play_count DESC, last_played_at DESC, track_id"),
    "top-rated": ("rating>0", "rating DESC, play_count DESC, last_played_at DESC, track_id"),
    "most-skipped": ("skip_count>0", "skip_count DESC, play_count, track_id"),
    # Loved once, not heard for a month.
    "forgotten-favorites": ("(play_count>=3 OR rating>=4) AND skip_count<=play_count AND COALESCE(last_played_at,0)<:month", "rating DESC, play_count DESC, last_played_at, track_id"),
}


def rows(found):
    return [dict(one) for one in found]


def smart(base, name, limit=50, now=None):
    if name not in LISTS:
        raise HistoryError("There is no list %r. Lists: %s" % (name, ", ".join(LISTS)))
    where, order = LISTS[name]
    return rows(base.execute("SELECT %s FROM tracks WHERE %s ORDER BY %s LIMIT :n" % (FIELDS, where, order),
                             {"n": whole(limit), "month": int(time.time() if now is None else now) - 30 * 86400}))


def like(text):
    return "%" + re.sub(r"([\\%_])", r"\\\1", str(text)) + "%"


def stats(base, top=10, recent=10, skips=5, start=0, artist=""):
    """Totals, and the most played, latest and most skipped songs since `start`."""
    if not start:
        where, given = "(play_count>0 OR skip_count>0 OR total_listened_ms>0)", {"artist": like(artist)}
        if artist:
            where += " AND artist LIKE :artist ESCAPE '\\'"
        total = dict(base.execute("""SELECT COALESCE(SUM(play_count),0) plays, COALESCE(SUM(skip_count),0) skips, COALESCE(SUM(total_listened_ms),0) listened_ms,
          COUNT(CASE WHEN play_count>0 THEN 1 END) songs, MIN(first_played_at) first_at, MAX(last_played_at) last_at
          FROM tracks WHERE """ + where, given).fetchone())
        def take_all(cond, order, n):
            return rows(base.execute("SELECT %s FROM tracks WHERE %s AND %s ORDER BY %s LIMIT :n" % (FIELDS, cond, where, order), dict(given, n=whole(n)))) if whole(n) else []
        artists = rows(base.execute("""SELECT artist, SUM(play_count) play_count, SUM(total_listened_ms) total_listened_ms FROM tracks
          WHERE """ + where + " AND artist<>'' GROUP BY artist HAVING SUM(play_count)>0 ORDER BY 2 DESC, 3 DESC, 1 LIMIT :n", dict(given, n=whole(top)))) if whole(top) else []
        return {"total": total, "top": take_all("play_count>0", "play_count DESC, total_listened_ms DESC, track_id", top), "top_artists": artists,
                "recent": take_all("play_count>0", "last_played_at DESC, track_id", recent), "skipped": take_all("skip_count>0", "skip_count DESC, track_id", skips)}
    where, given = "p.started_at>=:start", {"start": start, "artist": like(artist)}
    if artist:
        where += " AND t.artist LIKE :artist ESCAPE '\\'"
    total = dict(base.execute("""SELECT COALESCE(SUM(p.completed),0) plays, COALESCE(SUM(p.skipped),0) skips, COALESCE(SUM(p.listened_ms),0) listened_ms,
      COUNT(DISTINCT CASE WHEN p.completed THEN p.track_id END) songs, MIN(p.started_at) first_at, MAX(p.ended_at) last_at
      FROM plays p JOIN tracks t USING(track_id) WHERE """ + where, given).fetchone())
    query = """SELECT t.track_id, t.uri, t.title, t.artist, t.album, t.duration_ms, t.rating, t.notes, SUM(p.completed) play_count, SUM(p.skipped) skip_count,
      SUM(p.listened_ms) total_listened_ms, MIN(p.started_at) first_played_at, MAX(p.ended_at) last_played_at
      FROM plays p JOIN tracks t USING(track_id) WHERE """ + where + " GROUP BY t.track_id "
    def take(having, order, n):
        return rows(base.execute(query + "HAVING %s ORDER BY %s LIMIT :n" % (having, order), dict(given, n=whole(n)))) if whole(n) else []
    artists = rows(base.execute("""SELECT t.artist, SUM(p.completed) play_count, SUM(p.listened_ms) total_listened_ms FROM plays p JOIN tracks t USING(track_id)
      WHERE """ + where + " AND t.artist<>'' GROUP BY t.artist HAVING SUM(p.completed)>0 ORDER BY 2 DESC, 3 DESC, 1 LIMIT :n", dict(given, n=whole(top)))) if whole(top) else []
    return {"total": total, "top": take("SUM(p.completed)>0", "play_count DESC, total_listened_ms DESC, t.track_id", top), "top_artists": artists,
            "recent": take("SUM(p.completed)>0", "last_played_at DESC, t.track_id", recent), "skipped": take("SUM(p.skipped)>0", "skip_count DESC, t.track_id", skips)}


def find(base, text, limit=20):
    """Songs by id, uri or link, or by words of the artist and title, best known first."""
    name = track_id(text)
    found = rows(base.execute("SELECT %s FROM tracks WHERE track_id=?" % FIELDS, (name,))) if name else []
    words = str(text or "").split()
    if found or not words:
        return found
    return rows(base.execute("SELECT %s FROM tracks WHERE %s ORDER BY play_count DESC, last_played_at DESC, track_id LIMIT ?" % (
        FIELDS, " AND ".join(["(artist||' '||title||' '||album) LIKE ? ESCAPE '\\'"] * len(words))), [like(word) for word in words] + [whole(limit)]))


def track(base, name):
    row = base.execute("SELECT %s FROM tracks WHERE track_id=?" % FIELDS, (name,)).fetchone()
    if not row:
        return None
    return dict(row, plays=rows(base.execute("SELECT started_at, ended_at, listened_ms, completed, skipped, context_uri, device_name, source FROM plays WHERE track_id=? ORDER BY started_at DESC LIMIT 20", (name,))))


def rate(base, song, rating=None, note=None):
    if rating is not None and (isinstance(rating, bool) or not re.fullmatch(r"[0-5]", str(rating))):
        raise HistoryError("A rating is 0 (none) to 5 stars.")
    with change(base):
        name = know(base, song)
        if rating is not None:
            base.execute("UPDATE tracks SET rating=? WHERE track_id=?", (int(rating), name))
        if note is not None:
            base.execute("UPDATE tracks SET notes=? WHERE track_id=?", (str(note)[:4000], name))
    return track(base, name)


def names(song):
    """id, title and artist of a song however it was written: our rows, the Web API's, a uri."""
    if isinstance(song, str):
        return track_id(song), "", ""
    if not isinstance(song, dict):
        return "", "", ""
    for inner in ("track", "item"):
        if isinstance(song.get(inner), dict):
            song = song[inner]
    artist = song.get("artist") or song.get("subtitle") or ""
    if not artist and isinstance(song.get("artists"), list):
        artist = ", ".join(str(one.get("name", "") if isinstance(one, dict) else one) for one in song["artists"])
    return track_id(song.get("track_id") or song.get("id") or song.get("uri")), str(song.get("title") or song.get("name") or ""), str(artist)


def unheard(base, songs, also=()):
    """The songs with no play, by id or by artist and title; each of them once. `also` are more
    songs that count as heard."""
    ids, keys = set(), set()
    for row in base.execute("SELECT track_id, norm_key FROM tracks WHERE rating>0 OR track_id IN (SELECT track_id FROM plays)"):
        ids.add(row["track_id"]); keys.add(row["norm_key"])
    for song in also:
        name, title, artist = names(song)
        ids.add(name); keys.add(norm_key(artist, title))
    ids.discard(""); keys.discard(""); keys.discard(None)
    out = []
    for song in songs:
        name, title, artist = names(song)
        key = norm_key(artist, title)
        if not name and not key or name in ids or key in keys:
            continue
        if name: ids.add(name)
        if key: keys.add(key)
        out.append(song)
    return out


def shelf(base, limit=100):
    """All the LIB page needs, in one go."""
    return {"top": smart(base, "most-played", limit), "recent": smart(base, "recently-played", limit), "rated": smart(base, "top-rated", limit),
            "songs": {one["track_id"]: [one["play_count"], one["rating"]] for one in base.execute(
                "SELECT track_id, play_count, rating FROM tracks WHERE play_count>0 OR rating>0 ORDER BY last_played_at DESC LIMIT 20000")}}


# --- the commands the player uses --------------------------------------------------------------------
SONG = ("track-id", "uri", "title", "artist", "album", "duration-ms")
EVENT = ("started-at", "ended-at", "listened-ms", "context-uri", "device-name", "source", "event-key")


def song_flags(parser, more=()):
    for flag in SONG + tuple(more):
        parser.add_argument("--" + flag, default="")


def given(args, more=()):
    return {flag.replace("-", "_"): getattr(args, flag.replace("-", "_")) for flag in SONG + tuple(more)}


def record_all(base, args):
    events = json.loads(args.events) if args.events else [given(args, EVENT)]
    if not isinstance(events, list):
        raise HistoryError("--events takes a list")
    out = []
    for event in events:
        # One bad line does not take the others with it.
        try:
            out.append(record(base, event if isinstance(event, dict) else {}))
        except HistoryError as error:
            if len(events) == 1:
                raise
            out.append({"result": "refused", "error": str(error)})
    return out if args.events else out[0]


def main(argv=None):
    parser = argparse.ArgumentParser(prog="oma-history.py", description=__doc__.split("\n")[0])
    parser.add_argument("--db", default=None)
    todo = parser.add_subparsers(dest="do", required=True)
    one = todo.add_parser("record"); song_flags(one, EVENT); one.add_argument("--events", default="")
    one = todo.add_parser("rate"); song_flags(one); one.add_argument("--rating"); one.add_argument("--note")
    one = todo.add_parser("shelf"); one.add_argument("--limit", type=int, default=100)
    todo.add_parser("db-path")
    args = parser.parse_args(argv)
    try:
        if args.do == "db-path":
            print(db_path(args.db)); return 0
        with contextlib.closing(connect(args.db)) as base:
            out = record_all(base, args) if args.do == "record" else rate(base, given(args), args.rating, args.note) if args.do == "rate" else shelf(base, args.limit)
        print(json.dumps(out, ensure_ascii=False)); return 0
    except (HistoryError, sqlite3.Error, ValueError) as error:
        print("oma-history: %s" % error, file=sys.stderr); return 1


if __name__ == "__main__":
    sys.exit(main())
