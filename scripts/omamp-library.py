#!/usr/bin/env python3
"""The player's own library: music files of this computer, playlists that mix every source, songs
you liked outside Spotify, and what YouTube knows about a link.

One SQLite file on this computer. `serve` answers the player line by line; everything it can do is
also a command of its own, which the command-line tool uses. Standard library only; ffprobe and
ffmpeg read the files, yt-dlp asks YouTube."""
import argparse, concurrent.futures, contextlib, hashlib, json, math, os, re, shutil, sqlite3, subprocess, sys, tempfile, threading, time, unicodedata, urllib.parse

# --- names ----------------------------------------------------------------------------------------
STATE_NAME = "omamp"
DB_ENV = "OMAMP_LIBRARY_DB"
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), STATE_NAME)
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), STATE_NAME)
VERSION = 1

SOUND = (".mp3", ".flac", ".wav", ".ogg", ".oga", ".opus", ".m4a", ".aac", ".wma", ".aiff", ".aif", ".m4b", ".alac", ".mka", ".wv", ".weba", ".caf")
LISTS = (".m3u", ".m3u8")
COVERS = ("cover", "folder", "front", "album")
MOST_FILES = 200000
MOST_LIST = 2000
SCHEMA = """
CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE IF NOT EXISTS local_folders(path TEXT PRIMARY KEY, added_at INTEGER);
CREATE TABLE IF NOT EXISTS local_tracks(
  uri TEXT PRIMARY KEY, path TEXT, folder TEXT, title TEXT, artist TEXT, album TEXT, track_no INTEGER, duration_ms INTEGER,
  bitrate INTEGER, samplerate INTEGER, art_path TEXT, mtime REAL, size INTEGER, words TEXT, good INTEGER DEFAULT 1);
CREATE INDEX IF NOT EXISTS local_order ON local_tracks(good, artist COLLATE NOCASE, album COLLATE NOCASE, track_no, title COLLATE NOCASE);
CREATE INDEX IF NOT EXISTS local_album ON local_tracks(album, artist);
CREATE TABLE IF NOT EXISTS playlists(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL, source_url TEXT DEFAULT '', created_at INTEGER, updated_at INTEGER);
CREATE TABLE IF NOT EXISTS playlist_tracks(
  playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE, position INTEGER NOT NULL, uri TEXT NOT NULL, source TEXT NOT NULL,
  title TEXT, artist TEXT, album TEXT, duration_ms INTEGER, art_url TEXT, external_url TEXT, PRIMARY KEY(playlist_id, position));
CREATE TABLE IF NOT EXISTS likes(
  uri TEXT PRIMARY KEY, source TEXT, title TEXT, artist TEXT, album TEXT, duration_ms INTEGER, art_url TEXT, external_url TEXT, liked_at REAL);
"""


class LibraryError(Exception):
    pass


# --- small things ---------------------------------------------------------------------------------
def whole(value, top=10 ** 12):
    try:
        value = float(value)
    except (TypeError, ValueError, OverflowError):
        return 0
    return 0 if not math.isfinite(value) else max(0, min(top, int(value)))


def clean(text, most=500):
    """One line of text that every program can hold."""
    text = str(text if text is not None else "").encode("utf-8", "replace").decode("utf-8")
    return " ".join("".join(" " if unicodedata.category(one) in ("Cc", "Zl", "Zp") else one for one in text).split())[:most]


def plain(text):
    return " ".join(unicodedata.normalize("NFKC", str(text or "")).casefold().split())


def like(text):
    return "%" + re.sub(r"([\\%_])", r"\\\1", text) + "%"


def uri_of(path):
    return "file://" + urllib.parse.quote(os.fsencode(path))


def path_of(uri):
    if isinstance(uri, str):
        # Some file managers name this computer in the address.
        uri = re.sub(r"^file://localhost/", "file:///", uri, flags=re.I)
    if not isinstance(uri, str) or not uri.startswith("file:///") or "\0" in uri or "%00" in uri:
        return ""
    return os.fsdecode(urllib.parse.unquote_to_bytes(uri[7:]))


def shown(path):
    """A path as text that can be kept and printed, whatever bytes are in it."""
    return os.fsencode(path).decode("utf-8", "replace")


def source_of(uri):
    uri = str(uri or "")
    if path_of(uri):
        return "local"
    if re.fullmatch(r"yt:[A-Za-z0-9_-]{11}", uri):
        return "youtube"
    if re.fullmatch(r"spotify:(track|episode):[A-Za-z0-9]{1,64}", uri):
        return "spotify"
    return ""


def youtube_picture(name):
    return "https://i.ytimg.com/vi/%s/mqdefault.jpg" % name


def link_of(uri):
    """The address of a song on the web; "" for a file."""
    source = source_of(uri)
    if source == "youtube":
        return "https://www.youtube.com/watch?v=" + uri[3:]
    return "https://open.spotify.com/" + "/".join(uri.split(":")[1:]) if source == "spotify" else ""


def song(uri, title="", artist="", album="", duration_ms=0, art="", link="", **more):
    """A song as every list of the player knows it."""
    source = source_of(uri)
    return dict({"kind": "item", "type": "episode" if uri.startswith("spotify:episode:") else "track", "source": source, "id": uri.split(":")[2] if source == "spotify" else uri, "uri": uri,
                 "name": title or "Untitled", "title": title or "Untitled", "subtitle": artist or "", "artist": artist or "", "artists": [], "album": album or "", "albumItem": None,
                 "parentContext": None, "durationMs": duration_ms or 0, "imageUrl": art or (youtube_picture(uri[3:]) if source == "youtube" else ""), "externalUrl": link or link_of(uri)}, **more)


# --- the file -------------------------------------------------------------------------------------
def db_path(given=None):
    return os.path.abspath(os.path.expanduser(given or os.environ.get(DB_ENV) or os.path.join(STATE_DIR, "library.db")))


def connect(path=None):
    path = db_path(path)
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        if not os.path.exists(path):
            os.close(os.open(path, os.O_CREAT | os.O_RDWR, 0o600))
        for left in range(60, -1, -1):
            base = sqlite3.connect(path, timeout=8, isolation_level=None, check_same_thread=False)
            try:
                base.row_factory = sqlite3.Row
                base.execute("PRAGMA busy_timeout=8000")
                base.execute("PRAGMA foreign_keys=ON")
                if base.execute("PRAGMA journal_mode").fetchone()[0] != "wal":
                    base.execute("PRAGMA journal_mode=WAL")
                base.execute("PRAGMA synchronous=NORMAL")
                version = base.execute("PRAGMA user_version").fetchone()[0]
                if version > VERSION:
                    raise LibraryError("The library was written by a newer version of this player.")
                if version < VERSION:
                    with change(base):
                        for one in SCHEMA.split(";"):
                            if one.strip():
                                base.execute(one)
                        base.execute("PRAGMA user_version=%d" % VERSION)
                return base
            except sqlite3.OperationalError as error:
                base.close()
                if not left or not re.search("lock|busy", str(error)):
                    raise
                time.sleep(0.05)
            except BaseException:
                base.close()
                raise
    except (OSError, sqlite3.Error) as error:
        raise LibraryError("Could not open the library %s: %s" % (path, error))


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


def meta(base, key, usual=""):
    row = base.execute("SELECT value FROM meta WHERE key=?", (key,)).fetchone()
    return row[0] if row else usual


SETTINGS = {"youtube": r"on|off", "quality": r"best|opus|128k", "volume": r"0|1|0\.\d{1,4}"}


def set_meta(base, key, value):
    if key not in SETTINGS or not re.fullmatch(SETTINGS[key], str(value)):
        raise LibraryError("There is no such setting: %s = %s" % (clean(key, 40), clean(value, 40)))
    base.execute("INSERT INTO meta VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value", (key, str(value)))
    return {"ok": True}


# --- music folders --------------------------------------------------------------------------------
def music_folder():
    """The desktop's own music folder, or ~/Music; "" when there is none."""
    home, found = os.path.expanduser("~"), ""
    try:
        text = open(os.path.join(os.environ.get("XDG_CONFIG_HOME") or home + "/.config", "user-dirs.dirs"), encoding="utf-8").read()
        said = re.search(r'^XDG_MUSIC_DIR="([^"]*)"', text, re.M)
        found = said.group(1).replace("$HOME", home) if said else ""
    except (OSError, ValueError):
        pass
    for path in (found, home + "/Music"):
        if path and os.path.isdir(path) and os.path.realpath(path) != os.path.realpath(home):
            return os.path.realpath(path)
    return ""


def folders(base):
    if not meta(base, "folders-seen"):
        with change(base):
            first = music_folder()
            if first and not base.execute("SELECT 1 FROM local_folders").fetchone():
                base.execute("INSERT OR IGNORE INTO local_folders VALUES(?,?)", (shown(first), int(time.time())))
            base.execute("INSERT OR IGNORE INTO meta VALUES('folders-seen','1')")
    out = []
    for row in base.execute("SELECT path FROM local_folders ORDER BY added_at, path").fetchall():
        inside = under(row["path"])
        out.append({"path": row["path"], "there": os.path.isdir(row["path"]), "count": base.execute("SELECT COUNT(*) FROM local_tracks WHERE good=1 AND %s" % inside[0], inside[1]).fetchone()[0]})
    return out


def under(path):
    root = path.rstrip("/") + "/"
    # Between "root/" and "root0": everything below, read from no pattern.
    return "path>=? AND path<?", (root, root[:-1] + "0")


def add_folder(base, path):
    path = os.path.realpath(os.path.expanduser(path_of(path) or str(path)))
    if not os.path.isdir(path):
        raise LibraryError("That folder is not there: %s" % clean(shown(path), 200))
    if path == "/":
        raise LibraryError("Choose a folder with music in it, not the whole computer.")
    folders(base)
    base.execute("INSERT OR IGNORE INTO local_folders VALUES(?,?)", (shown(path), int(time.time())))
    return path


def remove_folder(base, path):
    with change(base):
        gone = base.execute("DELETE FROM local_folders WHERE path=?", (path,)).rowcount
        if gone:
            inside = under(path)
            kept = [under(row["path"]) for row in base.execute("SELECT path FROM local_folders")]
            base.execute("DELETE FROM local_tracks WHERE %s%s" % (inside[0], "".join(" AND NOT (%s)" % one[0] for one in kept)), inside[1] + tuple(part for one in kept for part in one[1]))
    return {"removed": gone}


def is_sound(path):
    return path.lower().endswith(SOUND) and not os.path.basename(path).startswith("._")


def walk(root, stop=None, progress=None):
    """Music files below a folder. Links to folders are not followed, so no loop has an end to find."""
    count = 0
    told = 0.0
    for where, dirs, files in os.walk(root, followlinks=False):
        dirs[:] = sorted(one for one in dirs if not one.startswith("."))
        if progress and time.monotonic() - told > 0.15:
            progress({"phase": "looking", "found": count, "done": 0, "total": count, "path": where})
            told = time.monotonic()
        for one in sorted(files):
            path = os.path.join(where, one)
            if is_sound(path) and os.path.isfile(path):
                yield path
                count += 1
                if progress and (count == 1 or count % 25 == 0 or time.monotonic() - told > 0.15):
                    progress({"phase": "looking", "found": count, "done": 0, "total": count, "path": where})
                    told = time.monotonic()
                if count >= MOST_FILES:
                    return
        if stop and stop():
            return
    if progress:
        progress({"phase": "looking", "found": count, "done": 0, "total": count, "path": root})


def probe(path):
    """Tags and sound of a file, or None when there is no sound in it."""
    try:
        done = subprocess.run(["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", "file:" + path], stdin=subprocess.DEVNULL, capture_output=True, timeout=30)
        said = json.loads(done.stdout.decode("utf-8", "replace") or "{}")
    except FileNotFoundError:
        raise LibraryError("ffprobe is not installed. It comes with ffmpeg.")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    streams = said.get("streams") or []
    sound = next((one for one in streams if one.get("codec_type") == "audio"), None)
    form = said.get("format") or {}
    if not sound or form.get("format_name") in ("hls", "concat"):
        return None
    tags = {}
    for group in (sound.get("tags"), form.get("tags")):
        for name, value in (group or {}).items():
            tags[str(name).lower()] = clean(value)
    name = clean(shown(os.path.splitext(os.path.basename(path))[0]))
    title, artist = tags.get("title", ""), tags.get("artist") or tags.get("album_artist") or tags.get("albumartist") or ""
    if not title:
        # "03 - Artist - Title", "Artist - Title", or just the name.
        bare = re.sub(r"^\d{1,3}[\s._-]+(?=\S)", "", name) or name
        parts = [one for one in bare.split(" - ") if one.strip()]
        title = " - ".join(parts[1:]) if len(parts) > 1 and not artist else bare
        artist = artist or (parts[0] if len(parts) > 1 else "")
    number = re.match(r"\d+", tags.get("track") or tags.get("tracknumber") or re.match(r"\d{0,3}", name).group(0) or "0")
    return {"title": title, "artist": artist, "album": tags.get("album", ""), "track_no": whole(number.group(0) if number else 0, 9999),
            "duration_ms": whole(whole_seconds(form.get("duration") or sound.get("duration")) * 1000), "bitrate": whole(form.get("bit_rate") or sound.get("bit_rate")) // 1000,
            "samplerate": whole(sound.get("sample_rate")), "picture": any(one.get("codec_type") == "video" for one in streams)}


def whole_seconds(value):
    try:
        value = float(value)
        return value if math.isfinite(value) and value > 0 else 0
    except (TypeError, ValueError):
        return 0


class Covers:
    """One small picture for each album: the one in the file, or the one beside it."""

    def __init__(self):
        self.home, self.lock, self.busy = os.path.join(CACHE_DIR, "covers"), threading.Lock(), {}

    def of(self, path, info, mtime):
        folder = os.path.dirname(path)
        beside = "" if info["picture"] else self.beside(folder)
        if not info["picture"] and not beside:
            return ""
        key = hashlib.sha1(os.fsencode("\0".join((folder, info["album"] or os.path.basename(path), beside)))).hexdigest()
        with self.lock:
            turn = self.busy.setdefault(key, threading.Lock())
        with turn:
            target = os.path.join(self.home, key + ".jpg")
            fresh = beside and os.path.getmtime(beside) or mtime
            if os.path.exists(target) and os.path.getmtime(target) >= fresh:
                return target
            return target if self.make(beside or path, target) else ""

    def beside(self, folder):
        try:
            names = sorted(os.listdir(folder))
        except OSError:
            return ""
        for want in COVERS:
            for one in names:
                stem, end = os.path.splitext(one)
                if stem.lower() == want and end.lower() in (".jpg", ".jpeg", ".png", ".webp") and os.path.isfile(os.path.join(folder, one)):
                    return os.path.join(folder, one)
        return ""

    def make(self, source, target):
        os.makedirs(self.home, mode=0o700, exist_ok=True)
        hand, part = tempfile.mkstemp(suffix=".jpg", dir=self.home)
        os.close(hand)
        try:
            done = subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-y", "-i", "file:" + source, "-map", "0:v:0", "-frames:v", "1", "-an",
                "-vf", "scale=256:256:force_original_aspect_ratio=increase,crop=256:256", "-q:v", "3", "file:" + part], stdin=subprocess.DEVNULL, capture_output=True, timeout=30)
            if done.returncode or not os.path.getsize(part):
                return False
            os.replace(part, target)
            return True
        except (OSError, subprocess.TimeoutExpired):
            return False
        finally:
            with contextlib.suppress(OSError):
                os.unlink(part)


covers = Covers()


def read_file(path):
    stat = os.stat(path)
    info = probe(path)
    row = {"uri": uri_of(path), "path": shown(path), "folder": shown(os.path.basename(os.path.dirname(path))), "mtime": stat.st_mtime, "size": stat.st_size}
    if not info or not info["samplerate"] or not info["duration_ms"] and stat.st_size < 10000:
        return dict(row, title="", artist="", album="", track_no=0, duration_ms=0, bitrate=0, samplerate=0, art_path="", words="", good=0)
    art = covers.of(path, info, stat.st_mtime)
    del info["picture"]
    return dict(row, **info, art_path=shown(art), words=plain(" ".join((info["artist"], info["title"], info["album"], row["folder"]))), good=1)


def keep(base, rows):
    names = ("uri", "path", "folder", "title", "artist", "album", "track_no", "duration_ms", "bitrate", "samplerate", "art_path", "mtime", "size", "words", "good")
    with change(base):
        base.executemany("INSERT OR REPLACE INTO local_tracks(%s) VALUES(%s)" % (",".join(names), ",".join(":" + one for one in names)), rows)


def index(base, paths, tell=None, progress=None):
    """Reads the files that are new or have changed. Returns how many were read."""
    known = {row["uri"]: (row["mtime"], row["size"]) for row in base.execute("SELECT uri, mtime, size FROM local_tracks")}
    todo = []
    for path in paths:
        try:
            stat = os.stat(path)
        except OSError:
            continue
        if known.get(uri_of(path)) != (stat.st_mtime, stat.st_size):
            todo.append(path)
    already = len(paths) - len(todo)
    if not todo:
        if progress:
            progress({"phase": "reading", "found": len(paths), "done": len(paths), "total": len(paths), "path": ""})
        return 0
    done, ready, last, told = 0, [], time.monotonic(), 0.0
    with concurrent.futures.ThreadPoolExecutor(max(2, min(12, (os.cpu_count() or 4) // 2))) as pool:
        jobs = {pool.submit(read_file, path): path for path in todo}
        for work in concurrent.futures.as_completed(jobs):
            done += 1
            try:
                ready.append(work.result())
            except OSError:
                pass
            if len(ready) >= 200 or time.monotonic() - last > 0.7:
                keep(base, ready)
                ready, last = [], time.monotonic()
                if tell:
                    tell({"done": done, "total": len(todo)})
            if progress and (done == 1 or done == len(todo) or time.monotonic() - told > 0.1):
                progress({"phase": "reading", "found": len(paths), "done": already + done, "total": len(paths), "path": jobs[work]})
                told = time.monotonic()
    keep(base, ready)
    # A song without a picture takes the one its album has.
    base.execute("""UPDATE local_tracks SET art_path=(SELECT o.art_path FROM local_tracks o WHERE o.art_path<>'' AND o.album=local_tracks.album AND o.artist=local_tracks.artist LIMIT 1)
      WHERE art_path='' AND album<>'' AND EXISTS(SELECT 1 FROM local_tracks o WHERE o.art_path<>'' AND o.album=local_tracks.album AND o.artist=local_tracks.artist)""")
    return done


def scan(base, only=None, tell=None, progress=None):
    """Looks through the watched folders, or one of them. A folder that is not there now (a drive
    that is not plugged in) keeps its songs."""
    began, roots = time.monotonic(), [only] if only else [one["path"] for one in folders(base)]
    paths, looked = [], []
    for root in roots:
        if os.path.isdir(root):
            looked.append(root)
            paths += walk(root, progress=progress)
    paths = list(dict.fromkeys(paths))
    there = {uri_of(path) for path in paths}
    if progress:
        progress({"phase": "reading", "found": len(paths), "done": 0, "total": len(paths), "path": ""})
    read = index(base, paths, tell, progress)
    gone = []
    for root in looked:
        inside = under(shown(root))
        gone += [(row["uri"],) for row in base.execute("SELECT uri FROM local_tracks WHERE %s" % inside[0], inside[1]) if row["uri"] not in there]
    # Files added one by one, from anywhere, and since deleted.
    roots = [under(row["path"]) for row in base.execute("SELECT path FROM local_folders")]
    for row in base.execute("SELECT uri, path FROM local_tracks").fetchall():
        if not any(low <= row["path"] < high for _, (low, high) in roots) and not os.path.isfile(path_of(row["uri"])):
            gone.append((row["uri"],))
    if gone:
        with change(base):
            base.executemany("DELETE FROM local_tracks WHERE uri=?", gone)
    return {"found": len(paths), "read": read, "gone": len(set(gone)), "count": local_count(base), "seconds": round(time.monotonic() - began, 2)}


def local_count(base):
    return base.execute("SELECT COUNT(*) FROM local_tracks WHERE good=1").fetchone()[0]


def local_song(row):
    return song(row["uri"], row["title"], row["artist"], row["album"], row["duration_ms"], uri_of(row["art_path"]) if row["art_path"] else "", description=row["folder"],
                path=row["path"], bitrate=row["bitrate"], samplerate=row["samplerate"])


def local(base, limit=0, start=0):
    rows = base.execute("SELECT * FROM local_tracks WHERE good=1 ORDER BY artist COLLATE NOCASE, album COLLATE NOCASE, track_no, title COLLATE NOCASE, uri LIMIT ? OFFSET ?", (whole(limit) or -1, whole(start)))
    return [local_song(row) for row in rows]


def search(base, text, limit=50):
    """Songs of this computer with all the words in them, those that begin with one first."""
    words = plain(text).split()[:12]
    if not words:
        return []
    rows = base.execute("SELECT * FROM local_tracks WHERE good=1 AND %s ORDER BY (words LIKE ? ESCAPE '\\') DESC, artist COLLATE NOCASE, album COLLATE NOCASE, track_no LIMIT ?" % " AND ".join(["words LIKE ? ESCAPE '\\'"] * len(words)),
                        [like(one) for one in words] + [like(words[0])[1:], whole(limit)])
    return [local_song(row) for row in rows]


# --- files that are handed over ------------------------------------------------------------------
def read_list(path):
    """The songs in an .m3u: files, YouTube links and Spotify links; the rest is left out."""
    try:
        with open(path, "rb") as file:
            data = file.read(8 * 1024 * 1024)
    except OSError as error:
        raise LibraryError("That list cannot be read: %s" % error.strerror)
    try:
        lines = data.decode("utf-8-sig").splitlines()
        raw = lambda line: os.fsencode(line)
    except UnicodeDecodeError:
        lines = data.decode("latin-1").splitlines()
        raw = lambda line: line.encode("latin-1")
    out, about = [], ("", "", 0)
    for line in lines:
        line = line.strip()
        if line.startswith("#EXTINF:"):
            found = re.match(r"#EXTINF:\s*(-?[\d.]+)[^,]*,(.*)", line)
            if found:
                artist, _, title = clean(found.group(2)).partition(" - ")
                about = (title, artist, whole(whole_seconds(found.group(1)) * 1000)) if title else (artist, "", whole(whole_seconds(found.group(1)) * 1000))
            continue
        if not line or line.startswith("#"):
            continue
        link = youtube_link(line)
        track = re.fullmatch(r"(?:spotify:|https?://open\.spotify\.com/(?:intl-[a-z-]+/)?)(track|episode)[:/]([A-Za-z0-9]{1,64})(?:\?.*)?", line)
        if link and link["video"]:
            out.append(song("yt:" + link["video"], about[0], about[1], "", about[2]))
        elif track:
            out.append(song("spotify:%s:%s" % track.groups(), about[0], about[1], "", about[2]))
        elif not re.match(r"[a-z][a-z0-9+.-]+://", line, re.I) or line.startswith("file:///"):
            where = path_of(line) or os.fsdecode(os.path.join(os.fsencode(os.path.dirname(path)), raw(line.replace("\\", "/") if "\\" in line and "/" not in line else line)))
            where = os.path.normpath(where)
            if is_sound(where) and os.path.isfile(where):
                out.append(where)
        about = ("", "", 0)
        if len(out) >= 20000:
            break
    return out


def take(base, given, tell=None):
    """Files, folders and lists as they come from a chooser or a drop, as songs in that order."""
    found, skipped = [], 0
    for one in given if isinstance(given, list) else [given]:
        path = path_of(one) or os.path.expanduser(str(one))
        if not path.startswith("/"):
            skipped += 1
        elif os.path.isdir(path):
            found += walk(path)
        elif path.lower().endswith(LISTS) and os.path.isfile(path):
            found += read_list(path)
        elif is_sound(path) and os.path.isfile(path):
            found.append(path)
        else:
            skipped += 1
    paths = [os.path.normpath(one) for one in found if isinstance(one, str)]
    index(base, list(dict.fromkeys(paths)), tell)
    known, uris = {}, list({uri_of(one) for one in paths})
    for at in range(0, len(uris), 500):
        part = uris[at:at + 500]
        known.update((row["uri"], local_song(row)) for row in base.execute("SELECT * FROM local_tracks WHERE good=1 AND uri IN (%s)" % ",".join("?" * len(part)), part))
    out = []
    for one in found:
        row = one if isinstance(one, dict) else known.get(uri_of(os.path.normpath(one)))
        if row:
            out.append(row)
        else:
            skipped += 1
    return {"tracks": out, "skipped": skipped}


def songs_of(base, uris):
    """What is known of these songs, for a list that only kept their addresses."""
    out = {}
    for uri in uris[:500]:
        row = base.execute("SELECT * FROM local_tracks WHERE good=1 AND uri=?", (uri,)).fetchone()
        if row:
            out[uri] = local_song(row)
    return out


# --- playlists that hold anything ----------------------------------------------------------------
def fields(track):
    """A song from the player, or from a list, as a row; refuses what no source can play."""
    if isinstance(track, str):
        track = {"uri": track}
    uri = str(track.get("uri") or "")
    source = source_of(uri)
    if not source:
        raise LibraryError("That song cannot be kept: %s" % clean(uri, 80))
    art, link = str(track.get("imageUrl") or track.get("art_url") or ""), str(track.get("externalUrl") or track.get("external_url") or "")
    return {"uri": uri, "source": source, "title": clean(track.get("name") or track.get("title")), "artist": clean(track.get("subtitle") or track.get("artist")), "album": clean(track.get("album")),
            "duration_ms": whole(track.get("durationMs") or track.get("duration_ms")), "art_url": art if re.match(r"(https|file)://", art) else "", "external_url": link if link.startswith("https://") else ""}


def kept_song(row, at=None):
    return song(row["uri"], row["title"], row["artist"], row["album"], row["duration_ms"], row["art_url"], row["external_url"], **({} if at is None else {"playlistPosition": at}))


def playlists(base):
    return [playlist_line(row) for row in base.execute("""SELECT p.*, COUNT(t.position) total, COUNT(DISTINCT t.source) sources, COALESCE(SUM(t.duration_ms),0) duration_ms
      FROM playlists p LEFT JOIN playlist_tracks t ON t.playlist_id=p.id GROUP BY p.id ORDER BY p.updated_at DESC, p.id DESC""")]


def playlist_line(row):
    return {"kind": "context", "type": "playlist", "own": True, "mix": row["kind"], "id": row["id"], "uri": "omamp:playlist:%d" % row["id"], "name": row["name"], "total": row["total"],
            "sources": row["sources"], "durationMs": row["duration_ms"], "sourceUrl": row["source_url"] or "", "subtitle": "YouTube" if row["kind"] == "youtube" else "On this computer", "imageUrl": "", "externalUrl": "" if str(row["source_url"] or "").startswith("spotify:") else row["source_url"] or ""}


def one_playlist(base, which):
    """A playlist by its number, its address or its name."""
    text = str(which).strip()
    found = re.fullmatch(r"(?:omamp:playlist:)?(\d{1,12})", text)
    all_of = playlists(base)
    if found:
        for one in all_of:
            if one["id"] == int(found.group(1)):
                return one
    for same in (lambda one: one["name"] == text, lambda one: plain(one["name"]) == plain(text)):
        hits = [one for one in all_of if same(one)]
        if len(hits) == 1:
            return hits[0]
        if hits:
            raise LibraryError("Several playlists are called %r. Use the number: %s" % (clean(text, 80), ", ".join(str(one["id"]) for one in hits)))
    raise LibraryError("There is no such playlist: %s" % clean(text, 80))


def playlist(base, which):
    line = one_playlist(base, which)
    rows = base.execute("""SELECT t.*, l.art_path FROM playlist_tracks t LEFT JOIN local_tracks l ON l.uri=t.uri WHERE playlist_id=? ORDER BY position""", (line["id"],)).fetchall()
    out = []
    for at, row in enumerate(rows):
        one = kept_song(row, at)
        if row["art_path"]:
            one["imageUrl"] = uri_of(row["art_path"])
        out.append(one)
    return dict(line, tracks=out)


def touch(base, name):
    base.execute("UPDATE playlists SET updated_at=? WHERE id=?", (int(time.time()), name))


def fill(base, name, rows):
    base.execute("DELETE FROM playlist_tracks WHERE playlist_id=?", (name,))
    pour(base, name, 0, rows)


def pour(base, name, start, rows):
    base.executemany("""INSERT INTO playlist_tracks(playlist_id, position, uri, source, title, artist, album, duration_ms, art_url, external_url)
      VALUES(:playlist_id, :position, :uri, :source, :title, :artist, :album, :duration_ms, :art_url, :external_url)""",
      [dict(row, playlist_id=name, position=start + at) for at, row in enumerate(rows)])


def name_for(base, name, but=0):
    name = clean(name, 100)
    if not name:
        raise LibraryError("A playlist needs a name.")
    return name


def create(base, name, tracks=(), kind="mixed", source_url=""):
    rows, now = [fields(one) for one in tracks], int(time.time())
    if kind not in ("mixed", "youtube"):
        raise LibraryError("There is no such kind of playlist.")
    with change(base):
        made = base.execute("INSERT INTO playlists(name, kind, source_url, created_at, updated_at) VALUES(?,?,?,?,?)", (name_for(base, name), kind, source_url, now, now)).lastrowid
        pour(base, made, 0, rows)
    return one_playlist(base, made)


def rows_in(base, name):
    return [dict(row) for row in base.execute("SELECT uri, source, title, artist, album, duration_ms, art_url, external_url FROM playlist_tracks WHERE playlist_id=? ORDER BY position", (name,))]


def add(base, which, tracks):
    rows = [fields(one) for one in tracks]
    with change(base):
        line = one_playlist(base, which)
        pour(base, line["id"], base.execute("SELECT COALESCE(MAX(position),-1)+1 FROM playlist_tracks WHERE playlist_id=?", (line["id"],)).fetchone()[0], rows)
        touch(base, line["id"])
    return one_playlist(base, line["id"])


def remove(base, which, places):
    """Takes songs out: `places` are {at, uri}, so a list that has changed since loses nothing else."""
    with change(base):
        line = one_playlist(base, which)
        rows, gone = rows_in(base, line["id"]), {whole(one.get("at")) for one in places if isinstance(one, dict) and 0 <= whole(one.get("at")) < 10 ** 9}
        want = {whole(one.get("at")): one.get("uri") for one in places if isinstance(one, dict)}
        kept = [row for at, row in enumerate(rows) if not (at in gone and row["uri"] == want.get(at))]
        fill(base, line["id"], kept)
        touch(base, line["id"])
    return {"removed": len(rows) - len(kept)}


def move(base, which, at, to, uri=""):
    with change(base):
        line = one_playlist(base, which)
        rows = rows_in(base, line["id"])
        at, to = whole(at), whole(to)
        if at >= len(rows) or to >= len(rows) or uri and rows[at]["uri"] != uri:
            raise LibraryError("That song has moved. Load the list again.")
        rows.insert(to, rows.pop(at))
        fill(base, line["id"], rows)
        touch(base, line["id"])
    return {"ok": True}


def replace(base, which, tracks):
    rows = [fields(one) for one in tracks]
    with change(base):
        line = one_playlist(base, which)
        fill(base, line["id"], rows)
        touch(base, line["id"])
    return one_playlist(base, line["id"])


def delete(base, which):
    whole_list = playlist(base, which)
    base.execute("DELETE FROM playlists WHERE id=?", (whole_list["id"],))
    return whole_list


def export(base, which, path):
    line = playlist(base, which)
    path = os.path.abspath(os.path.expanduser(path_of(path) or str(path)))
    if not path.lower().endswith(LISTS):
        path += ".m3u8"
    out = ["#EXTM3U", "#PLAYLIST:" + line["name"]]
    for one in line["tracks"]:
        out.append("#EXTINF:%d,%s" % (one["durationMs"] // 1000 or -1, " - ".join(filter(None, (one["subtitle"], one["name"])))))
        where = path_of(one["uri"])
        # A name with a line break in it can only stand in a list as an address.
        out.append(one["uri"] if where and shown(where) != clean(shown(where), 10000) else shown(where) if where else one["externalUrl"])
    hand, part = tempfile.mkstemp(dir=os.path.dirname(path) if os.path.isdir(os.path.dirname(path)) else None)
    try:
        with os.fdopen(hand, "w", encoding="utf-8") as file:
            file.write("\n".join(out) + "\n")
        os.chmod(part, 0o644)
        shutil.move(part, path)
    except OSError as error:
        with contextlib.suppress(OSError):
            os.unlink(part)
        raise LibraryError("Could not write %s: %s" % (clean(shown(path), 200), error.strerror))
    return {"path": shown(path), "songs": len(line["tracks"])}


# --- songs you like ------------------------------------------------------------------------------
def likes(base):
    return [kept_song(row) for row in base.execute("SELECT * FROM likes ORDER BY liked_at DESC")]


def set_like(base, track, on):
    row = fields(track)
    if row["source"] == "spotify":
        raise LibraryError("Songs of Spotify are liked on Spotify.")
    if on:
        base.execute("INSERT OR REPLACE INTO likes VALUES(:uri, :source, :title, :artist, :album, :duration_ms, :art_url, :external_url, :now)", dict(row, now=time.time()))
    else:
        base.execute("DELETE FROM likes WHERE uri=?", (row["uri"],))
    return {"ok": True}


# --- YouTube -------------------------------------------------------------------------------------
HOSTS = ("youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "www.youtube-nocookie.com", "youtube-nocookie.com", "youtu.be", "www.youtu.be")


def youtube_link(text):
    """The video and the playlist in a YouTube address, or None. Only their names are kept: what is
    asked of yt-dlp is put together again from those."""
    text = str(text or "").strip()
    if len(text) > 2000 or re.search(r"\s", text):
        return None
    if not re.match(r"https?://", text, re.I):
        if not re.match(r"(?:[a-z-]+\.)?(?:youtube\.com|youtube-nocookie\.com|youtu\.be)/", text, re.I):
            return None
        text = "https://" + text
    try:
        parts = urllib.parse.urlsplit(text)
        asked = urllib.parse.parse_qs(parts.query)
        host = (parts.hostname or "").lower()
    except ValueError:
        return None
    if host not in HOSTS:
        return None
    way = [one for one in parts.path.split("/") if one]
    name = way[0] if host.endswith("youtu.be") and way else way[1] if len(way) > 1 and way[0] in ("shorts", "live", "embed", "v") else (asked.get("v") or [""])[0]
    name = name if re.fullmatch(r"[A-Za-z0-9_-]{11}", name) else ""
    many = (asked.get("list") or [""])[0]
    many = many if re.fullmatch(r"[A-Za-z0-9_-]{2,80}", many) else ""
    return {"video": name, "list": many} if name or many else None


def reason(text):
    text = str(text or "")
    for sign, words in ((r"private|sign in to view|does not have access", "This is private on YouTube"), (r"confirm your age|age.restricted", "YouTube wants a sign-in for this one (age limit)"),
                        (r"not a bot|sign in to confirm", "YouTube wants a sign-in right now. Try again later"), (r"blocked it in your|not available in your country", "This is blocked in your country"),
                        (r"resolv|resolution|network|timed? ?out|connection|unreachable|Errno -", "YouTube cannot be reached. Is the internet on?"),
                        (r"does not exist|unavailable|not available|removed|terminated|unviewable|404", "YouTube does not have this any more"), (r"403|forbidden", "YouTube refused. Updating yt-dlp often helps")):
        if re.search(sign, text, re.I):
            return words
    return "YouTube gave no answer that can be read. Updating yt-dlp often helps"


def ask_youtube(*more, address, seconds=60):
    tool = shutil.which("yt-dlp")
    if not tool:
        raise LibraryError("yt-dlp is not installed. YouTube needs it.")
    try:
        done = subprocess.run([tool, "--ignore-config", "--no-warnings", "--socket-timeout", "15", *more, "--", address], stdin=subprocess.DEVNULL, capture_output=True, timeout=seconds)
    except subprocess.TimeoutExpired:
        raise LibraryError("YouTube did not answer in time.")
    except OSError as error:
        raise LibraryError("yt-dlp did not start: %s" % error.strerror)
    text = done.stdout.decode("utf-8", "replace").strip()
    if done.returncode and not text:
        raise LibraryError(reason(done.stderr.decode("utf-8", "replace")))
    try:
        said = json.loads(text.split("\n")[-1])
    except ValueError:
        said = None
    if not isinstance(said, dict):
        raise LibraryError(reason(done.stderr.decode("utf-8", "replace")))
    return said


DRESS = r"\s*[(\[【][^()\[\]【】]*\b(?:official|officiel|lyrics?|audio|video|visuali[sz]er|m/?v|hd|hq|4k|remastered in)\b[^()\[\]【】]*[)\]】]"


def youtube_song(said):
    """A song from what YouTube tells about a video. Titles are written "Artist - Song (Official
    Video)" there; the lyrics and the history want them apart."""
    name = str(said.get("id") or "")
    if not re.fullmatch(r"[A-Za-z0-9_-]{11}", name):
        return None
    title, by = clean(said.get("title")), clean(said.get("channel") or said.get("uploader"))
    if title in ("[Private video]", "[Deleted video]"):
        return None
    track, artist = clean(said.get("track")), clean(said.get("artist") or ", ".join(map(str, said.get("artists") or [])))
    if track and artist:
        title, by = track, artist
    else:
        bare = re.sub(DRESS, "", title, flags=re.I).strip() or title
        first, _, rest = bare.partition(" - ")
        if by.endswith(" - Topic"):
            title, by = bare, by[:-8]
        elif rest.strip() and first.strip():
            title, by = rest.strip(), first.strip()
        else:
            title = bare
    return song("yt:" + name, title, re.sub(r"VEVO$", "", by) or by, clean(said.get("album")), whole(whole_seconds(said.get("duration")) * 1000))


def youtube_list(name, first=""):
    # A YouTube Mix (RD...) only answers with a seed video (?v=...&list=RD...) or &playnext=1,
    # and is an endless radio stream so cap it cleanly at 50 tracks.
    if not first and name.startswith("RD"):
        m = re.fullmatch(r"RD(?:AMVM|MM)?([A-Za-z0-9_-]{11})", name)
        if m:
            first = m.group(1)
    mix = name.startswith("RD")
    cap = 50 if mix else MOST_LIST
    if mix and first:
        url = "https://www.youtube.com/watch?v=%s&list=%s" % (first, name)
    elif mix:
        url = "https://www.youtube.com/playlist?list=%s&playnext=1" % name
    else:
        url = "https://www.youtube.com/playlist?list=" + name
    said = ask_youtube("--flat-playlist", "--playlist-end", str(cap), "-J", address=url)
    tracks = [one for one in map(youtube_song, [row for row in said.get("entries") or [] if isinstance(row, dict)]) if one]
    if not tracks:
        raise LibraryError("There is nothing to play in that playlist.")
    return {"kind": "playlist", "title": clean(said.get("title"), 100) or "YouTube playlist", "list": name, "video": first, "url": url,
            "tracks": tracks, "total": whole(said.get("playlist_count")) or len(tracks)}


# The same choices as in omamp-mpv.py.
FORMATS = {"best": "bestaudio/best", "opus": "bestaudio[acodec=opus]/bestaudio/best", "128k": "bestaudio[ext=m4a][abr<=140]/bestaudio[abr<=140]/bestaudio/best"}


def youtube_look(text, quality=""):
    """What a link stands for: one song, or a playlist with its songs. With a quality, one song also
    says where its sound is, so it can start without asking YouTube a second time."""
    link = youtube_link(text)
    if not link:
        raise LibraryError("That is not a link to a YouTube song or playlist.")
    if link["list"]:
        try:
            found = youtube_list(link["list"], link["video"])
        except LibraryError:
            if not link["video"]:
                raise
        else:
            if link["video"]:
                mine = next((one for one in found["tracks"] if one["uri"] == "yt:" + link["video"]), None)
                found["song"] = mine or youtube_one(link["video"])
            return found
    out = {"kind": "song"}
    out["song"] = youtube_one(link["video"], quality, out)
    return out


def youtube_one(name, quality="", into=None):
    sound = quality in FORMATS and into is not None
    said = ask_youtube("--no-playlist", "--skip-download", *(["-f", FORMATS[quality]] if sound else []),
        "--print", "%(.{id,title,channel,uploader,track,artist,artists,album,duration,is_live" + (",url,http_headers" if sound else "") + "})j", address="https://www.youtube.com/watch?v=" + name)
    if sound and str(said.get("url") or "").startswith("https://"):
        headers = said.get("http_headers")
        into["stream"] = {"url": said["url"], "agent": str(headers.get("User-Agent") or "") if isinstance(headers, dict) else ""}
    found = youtube_song(said)
    if not found:
        raise LibraryError("This is private on YouTube")
    return found


def youtube_search(text, limit=12):
    text = clean(text, 200)
    if not text:
        return []
    said = ask_youtube("--flat-playlist", "-J", address="ytsearch%d:%s" % (max(1, min(50, whole(limit))), text), seconds=40)
    rows = [row for row in said.get("entries") or [] if isinstance(row, dict) and row.get("live_status") != "is_upcoming"]
    return [one for one in map(youtube_song, rows) if one]


def youtube_import(base, text, name=""):
    found = youtube_look(text)
    if found["kind"] != "playlist":
        raise LibraryError("That link is one song, not a playlist.")
    return create(base, name or found["title"], found["tracks"], "youtube", found["url"])


def youtube_again(base, which):
    line = one_playlist(base, which)
    link = youtube_link(line["sourceUrl"])
    if not link or not link["list"]:
        raise LibraryError("This playlist did not come from YouTube.")
    found = youtube_list(link["list"], link["video"])
    return replace(base, line["id"], found["tracks"])


def tools():
    out = {}
    for name, flag in (("mpv", "--version"), ("yt-dlp", "--version"), ("ffprobe", "-version")):
        path = shutil.which(name)
        try:
            said = subprocess.run([path, flag], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=15).stdout if path else ""
            found = re.search(r"\d[\w.]*", said)
            out[name] = found.group(0) if found else "yes" if path else ""
        except (OSError, subprocess.TimeoutExpired):
            out[name] = ""
    return out


def state(base):
    return {"folders": folders(base), "count": local_count(base), "playlists": playlists(base), "likes": likes(base), "youtube": meta(base, "youtube", "on") != "off",
            "quality": meta(base, "quality", "best"), "volume": float(meta(base, "volume", "0.8"))}


# --- answering the player ------------------------------------------------------------------------
# name: (what does it, whether it can take long)
WORK = {
    "state": (lambda base, ask, tell: state(base), False),
    "local": (lambda base, ask, tell: local(base, ask.get("limit"), ask.get("start")), False),
    "search": (lambda base, ask, tell: search(base, ask.get("text"), ask.get("limit") or 50), False),
    "songs": (lambda base, ask, tell: songs_of(base, ask.get("uris") or []), False),
    "set": (lambda base, ask, tell: set_meta(base, ask.get("key"), ask.get("value")), False),
    "add-folder": (lambda base, ask, tell: scan(base, add_folder(base, ask.get("path")), tell), True),
    "remove-folder": (lambda base, ask, tell: remove_folder(base, str(ask.get("path"))), False),
    "scan": (lambda base, ask, tell: scan(base, None, tell), True),
    "take": (lambda base, ask, tell: take(base, ask.get("paths") or [], tell), True),
    "playlist": (lambda base, ask, tell: playlist(base, ask.get("id")), False),
    "create": (lambda base, ask, tell: create(base, ask.get("name"), ask.get("tracks") or [], ask.get("kind") or "mixed", str(ask.get("url") or "")), False),
    "add": (lambda base, ask, tell: add(base, ask.get("id"), ask.get("tracks") or []), False),
    "remove": (lambda base, ask, tell: remove(base, ask.get("id"), ask.get("places") or []), False),
    "move": (lambda base, ask, tell: move(base, ask.get("id"), ask.get("at"), ask.get("to"), ask.get("uri") or ""), False),
    "replace": (lambda base, ask, tell: replace(base, ask.get("id"), ask.get("tracks") or []), False),
    "delete": (lambda base, ask, tell: delete(base, ask.get("id")), False),
    "export": (lambda base, ask, tell: export(base, ask.get("id"), ask.get("path")), False),
    "like": (lambda base, ask, tell: set_like(base, ask.get("track") or {}, ask.get("on") is True), False),
    "yt-look": (lambda base, ask, tell: youtube_look(ask.get("url"), str(ask.get("quality") or "")), True),
    "yt-search": (lambda base, ask, tell: youtube_search(ask.get("text"), ask.get("limit") or 12), True),
    "yt-again": (lambda base, ask, tell: youtube_again(base, ask.get("id")), True),
    "tools": (lambda base, ask, tell: tools(), True),
}


def serve(path):
    talk = threading.Lock()

    def say(**answer):
        with talk:
            try:
                sys.stdout.write(json.dumps(answer, ensure_ascii=False) + "\n")
                sys.stdout.flush()
            except (BrokenPipeError, ValueError):
                os._exit(0)

    def work(ask, base):
        n, own = ask.get("n"), None
        try:
            act, slow = WORK[ask.get("do")]
            if slow:
                base = own = connect(path)
            say(n=n, ok=True, data=act(base, ask, lambda news: say(n=n, progress=news)))
        except LibraryError as error:
            say(n=n, ok=False, error=str(error))
        except KeyError:
            say(n=n, ok=False, error="There is no such request")
        except Exception as error:  # one bad request does not end the talk
            say(n=n, ok=False, error="The library could not do that: %s" % clean(error, 160))
        finally:
            if own:
                own.close()

    with contextlib.closing(connect(path)) as base, concurrent.futures.ThreadPoolExecutor(4) as pool:
        for line in sys.stdin.buffer:
            try:
                ask = json.loads(line)
            except ValueError:
                continue
            if not isinstance(ask, dict):
                continue
            if WORK.get(ask.get("do"), (None, False))[1]:
                pool.submit(work, ask, None)
            else:
                work(ask, base)
        # The player is gone: nobody waits for what is still being asked.
        sys.stdout.flush()
        os._exit(0)


def main(argv=None):
    parser = argparse.ArgumentParser(prog="omamp-library.py", description=__doc__.split("\n")[0])
    parser.add_argument("--db", default=None)
    todo = parser.add_subparsers(dest="do", required=True)
    todo.add_parser("serve")
    one = todo.add_parser("ask", help="one request in JSON, as the player sends them")
    one.add_argument("request")
    todo.add_parser("db-path")
    args = parser.parse_args(argv)
    try:
        if args.do == "db-path":
            print(db_path(args.db))
        elif args.do == "serve":
            serve(args.db)
        else:
            ask = json.loads(args.request)
            if not isinstance(ask, dict) or ask.get("do") not in WORK:
                raise LibraryError("There is no such request")
            with contextlib.closing(connect(args.db)) as base:
                print(json.dumps(WORK[ask["do"]][0](base, ask, lambda news: None), ensure_ascii=False))
        return 0
    except (LibraryError, sqlite3.Error, ValueError) as error:
        print("omamp-library: %s" % error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
