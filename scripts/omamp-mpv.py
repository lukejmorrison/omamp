#!/usr/bin/env python3
"""Plays files of this computer and songs of YouTube for the player, through mpv without a window.

One command in JSON per line on stdin, news in JSON per line on stdout. mpv starts with the first
song and goes when stdin closes. While nothing plays, nothing is said. Standard library only."""
import ctypes, json, math, os, queue, re, selectors, shutil, signal, socket, subprocess, sys, tempfile, threading, time, urllib.parse

BANDS = (60, 170, 310, 600, 1000, 3000, 6000, 12000, 14000, 16000)
# How wide each band is, in octaves: the upper three stand close together.
WIDTHS = (1.4, 1.2, 0.95, 0.85, 1.2, 1.3, 1.0, 0.45, 0.25, 0.5)
MOST_DB = 12.0
FLAT = (0.0, (0.0,) * 10)
KEEP_S = 20 * 60
TICK_S = 0.25
FORMATS = {"best": "bestaudio/best", "opus": "bestaudio[acodec=opus]/bestaudio/best", "128k": "bestaudio[ext=m4a][abr<=140]/bestaudio[abr<=140]/bestaudio/best"}


def number(value, low, high, usual=0.0):
    try:
        value = float(value)
    except (TypeError, ValueError, OverflowError):
        return usual
    return max(low, min(high, value)) if math.isfinite(value) else usual


def local_path(uri):
    """The path in a file:// address of this computer; "" for anything else."""
    if not isinstance(uri, str) or not uri.startswith("file:///") or "\0" in uri or "%00" in uri:
        return ""
    return os.fsdecode(urllib.parse.unquote_to_bytes(uri[7:]))


def video_id(uri):
    found = re.fullmatch(r"yt:([A-Za-z0-9_-]{11})", str(uri or ""))
    return found.group(1) if found else ""


def db(level):
    return round(number(level, -1, 1) * MOST_DB, 2)


def chain(preamp, bands):
    """The ten bands as one mpv filter. Each part has a name, so it can be turned while it plays.
    The limiter only touches what the bands push over the top."""
    parts = ["volume@pre=volume=%gdB:eval=frame" % preamp]
    parts += ["equalizer@b%d=f=%d:t=o:w=%g:g=%g" % (at, BANDS[at], WIDTHS[at], bands[at]) for at in range(10)]
    return "@eq:lavfi=[%s,alimiter@lim=limit=0.98:level=0:attack=4:release=80]" % ",".join(parts)


def with_parent():
    # Gone with the player even when that is killed.
    try:
        ctypes.CDLL(None).prctl(1, signal.SIGTERM)
    except (OSError, AttributeError):
        pass


class Mpv:
    """mpv and the socket it is spoken to through."""

    def __init__(self):
        self.program = self.link = None
        self.home, self.left, self.unsent, self.serial, self.waiting = "", b"", b"", 0, {}

    def start(self):
        if self.program and self.program.poll() is None and self.link:
            return
        self.stop()
        found = shutil.which("mpv")
        if not found:
            raise OSError("mpv is not installed")
        base = os.environ.get("XDG_RUNTIME_DIR")
        self.home = tempfile.mkdtemp(prefix="omamp-", dir=base if base and os.path.isdir(base) else None)
        path = os.path.join(self.home, "mpv")
        # For the tests: another way out for the sound, and one more certificate to trust.
        sink, trusted = os.environ.get("OMAMP_MPV_AO", ""), os.environ.get("OMAMP_MPV_CA", "")
        self.program = subprocess.Popen([found, "--no-config", "--no-terminal", "--no-video", "--vo=null", "--audio-display=no", "--idle=yes", "--keep-open=no",
            "--load-scripts=no", "--ytdl=no", "--input-default-bindings=no", "--input-media-keys=no", "--input-ipc-server=" + path, "--audio-client-name=omAmp",
            "--volume-max=100", "--gapless-audio=weak", "--cache=auto", "--demuxer-max-bytes=24MiB", "--demuxer-max-back-bytes=8MiB", "--network-timeout=15"]
            + (["--ao=" + sink] if re.fullmatch(r"[a-z]{1,16}", sink) else []) + (["--tls-ca-file=" + trusted] if trusted else []),
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, preexec_fn=with_parent)
        until = time.monotonic() + 6
        while True:
            link = socket.socket(socket.AF_UNIX)
            try:
                link.connect(path)
                break
            except OSError:
                link.close()
                if self.program.poll() is not None or time.monotonic() > until:
                    self.stop()
                    raise OSError("mpv did not start")
                time.sleep(0.02)
        link.setblocking(False)
        self.link = link
        for at, name in enumerate(("pause", "duration", "paused-for-cache", "audio-bitrate", "audio-params", "idle-active")):
            self.say("observe_property", at + 1, name)

    def say(self, *command, then=None):
        if not self.link:
            return
        self.serial += 1
        if then:
            self.waiting[self.serial] = then
        self.unsent += (json.dumps({"command": list(command), "request_id": self.serial}) + "\n").encode()
        self.send()

    def send(self):
        """As much as mpv takes now; the rest when it reads again. Never waits: mpv may itself be
        waiting for us to read."""
        while self.link and self.unsent:
            try:
                self.unsent = self.unsent[self.link.send(self.unsent):]
            except OSError as error:
                if not isinstance(error, BlockingIOError):
                    self.unsent = b""
                return

    def read(self):
        """The news from mpv; None when it is gone."""
        try:
            data = self.link.recv(65536)
        except BlockingIOError:
            return []
        except OSError:
            return None
        if not data:
            return None
        *lines, self.left = (self.left + data).split(b"\n")
        out = []
        for line in lines:
            try:
                out.append(json.loads(line))
            except ValueError:
                pass
        return out

    def stop(self):
        if self.link:
            self.link.close()
        if self.program and self.program.poll() is None:
            self.program.terminate()
            try:
                self.program.wait(1.5)
            except subprocess.TimeoutExpired:
                self.program.kill()
                self.program.wait()
        if self.home:
            shutil.rmtree(self.home, ignore_errors=True)
        self.program, self.link, self.home, self.left, self.unsent, self.waiting = None, None, "", b"", b"", {}


class Finder:
    """Where the sound of a YouTube song is. Kept for 20 minutes, asked for once at a time."""

    def __init__(self, done):
        self.done, self.kept, self.asking, self.lock = done, {}, {}, threading.Lock()

    def have(self, name, quality):
        found = self.kept.get((name, quality))
        return found[1] if found and time.monotonic() - found[0] < KEEP_S else None

    def told(self, name, quality, stream):
        """The player already knows the address: it came along when the link was looked at."""
        address, agent = stream.get("url"), stream.get("agent")
        if isinstance(address, str) and address.startswith("https://") and len(address) < 20000:
            with self.lock:
                self.kept[(name, quality)] = (time.monotonic() - number(stream.get("age"), 0, 1e6), {"url": address, "http_headers": {"User-Agent": agent} if isinstance(agent, str) and agent else {}})

    def forget(self, name):
        with self.lock:
            for key in [key for key in self.kept if key[0] == name]:
                del self.kept[key]

    def ask(self, name, quality):
        key = (name, quality)
        with self.lock:
            if key in self.asking:
                return
            self.asking[key] = None
        threading.Thread(target=self.run, args=(key,), daemon=True).start()

    def run(self, key):
        found, problem = None, ""
        try:
            tool = shutil.which("yt-dlp")
            if not tool:
                raise OSError("yt-dlp is not installed")
            work = subprocess.Popen([tool, "--ignore-config", "--no-warnings", "--no-playlist", "--socket-timeout", "15", "-f", FORMATS[key[1]],
                "--print", "%(.{url,http_headers})j", "--", "https://www.youtube.com/watch?v=" + key[0]],
                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace", preexec_fn=with_parent)
            with self.lock:
                self.asking[key] = work
            try:
                said, wrong = work.communicate(timeout=45)
            except subprocess.TimeoutExpired:
                work.kill()
                work.communicate()
                raise OSError("YouTube did not answer")
            if work.returncode:
                raise OSError(reason(wrong))
            found = json.loads(said.strip().split("\n")[-1])
            if not str(found.get("url") or "").startswith("https://"):
                raise OSError("YouTube gave no sound for this one")
        except (OSError, ValueError, IndexError, AttributeError) as error:
            found, problem = None, str(error) or "YouTube gave no sound for this one"
        with self.lock:
            self.asking.pop(key, None)
            if found:
                self.kept[key] = (time.monotonic(), found)
                for old in sorted(self.kept, key=lambda one: self.kept[one][0])[:-40]:
                    del self.kept[old]
        self.done({"key": key, "found": found, "problem": problem})

    def stop(self):
        with self.lock:
            for work in self.asking.values():
                if work and work.poll() is None:
                    work.kill()


def reason(text):
    """Why yt-dlp would not, in a few words."""
    text = str(text or "")
    for sign, words in ((r"private", "This video is private"), (r"confirm your age|age.restricted", "YouTube wants a sign-in for this one (age limit)"),
                        (r"not a bot|sign in to confirm", "YouTube wants a sign-in right now. Try again later"),
                        (r"not available in your country|blocked it in your", "This video is blocked in your country"), (r"unavailable|removed|terminated|does not exist", "This video is not available"),
                        (r"live event|premieres in", "This one has not started yet"), (r"resolv|resolution|network|timed? ?out|connection|unreachable", "YouTube cannot be reached. Is the internet on?"),
                        (r"403|forbidden", "YouTube refused. Updating yt-dlp often helps")):
        if re.search(sign, text, re.I):
            return words
    return "YouTube gave no sound for this one. Updating yt-dlp often helps"


class Player:
    def __init__(self, out):
        self.out, self.mpv, self.news = out, Mpv(), queue.SimpleQueue()
        self.wake_r, self.wake_w = os.pipe()
        os.set_blocking(self.wake_r, False)
        self.finder = Finder(self.found)
        self.song = None          # what is asked for: { id, uri, start, paused, quality, tries }
        self.loaded = False       # mpv has it open
        self.silent = False       # it is open, but nothing has been heard of it yet
        self.entry = -1
        self.paused = False
        self.at = self.length = 0.0
        self.buffering, self.rate, self.sound = False, 0, {}
        self.volume, self.on, self.preamp, self.bands = 100.0, False, 0.0, [0.0] * 10
        self.filter = self.turning = None
        self.said, self.asked = None, 0.0

    def found(self, news):
        self.news.put(news)
        os.write(self.wake_w, b"x")

    def tell(self, **news):
        self.out(news)

    def state(self, force=False):
        song = self.song
        now = {"t": "state", "id": song["id"] if song else 0, "playing": bool(song) and not self.paused, "loading": bool(song) and (not self.loaded or self.buffering or self.silent and not self.paused),
               "position": round(self.at, 2), "duration": round(self.length, 2), "bitrate": self.rate, "samplerate": self.sound.get("samplerate") or 0, "channels": self.sound.get("channel-count") or 0}
        if force or now != self.said:
            self.said = now
            self.tell(**now)

    # --- what the player asks for
    def take(self, line):
        try:
            asked = json.loads(line)
        except ValueError:
            return
        if not isinstance(asked, dict):
            return
        do = asked.get("do")
        if do == "load":
            self.load(asked)
        elif do == "warm":
            # A song is on its way: have mpv up by then.
            try:
                self.ready()
            except OSError:
                pass
        elif do == "prepare":
            name = video_id(asked.get("uri"))
            if name and not self.finder.have(name, self.quality(asked)):
                self.finder.ask(name, self.quality(asked))
        elif do in ("play", "pause", "toggle"):
            self.paused = {"play": False, "pause": True}.get(do, not self.paused)
            if self.song:
                self.song["paused"] = self.paused
                self.mpv.say("set_property", "pause", self.paused)
            self.state(True)
        elif do == "seek" and self.song:
            to = number(asked.get("to"), 0, 1e7)
            self.at = min(to, self.length) if self.length else to
            if self.loaded:
                self.mpv.say("seek", to, "absolute+exact")
            else:
                self.song["start"] = to
            self.state(True)
        elif do == "volume":
            self.volume = number(asked.get("to"), 0, 100, 100.0)
            self.mpv.say("set_property", "volume", self.volume)
        elif do == "eq":
            self.equalize(asked)
        elif do == "stop":
            self.song, self.loaded, self.at, self.length = None, False, 0.0, 0.0
            self.mpv.say("stop")
            self.state(True)

    @staticmethod
    def quality(asked):
        return asked.get("quality") if asked.get("quality") in FORMATS else "best"

    def load(self, asked):
        whole = asked.get("id")
        self.song = {"id": whole if isinstance(whole, int) else 0, "uri": str(asked.get("uri") or ""), "start": number(asked.get("start"), 0, 1e7),
                     "paused": asked.get("paused") is True, "quality": self.quality(asked), "tries": 0}
        self.loaded, self.paused, self.at, self.length = False, self.song["paused"], self.song["start"], 0.0
        self.buffering, self.rate, self.sound = False, 0, {}
        self.mpv.say("stop")
        name, stream = video_id(self.song["uri"]), asked.get("stream")
        if name and isinstance(stream, dict) and not self.finder.have(name, self.song["quality"]):
            self.finder.told(name, self.song["quality"], stream)
        self.open()

    def open(self):
        song = self.song
        path, name = local_path(song["uri"]), video_id(song["uri"])
        try:
            if path:
                if not os.path.isfile(path):
                    raise OSError("This file is not there any more")
                self.play(path, {})
            elif name:
                have = self.finder.have(name, song["quality"])
                if have:
                    self.play(have["url"], have.get("http_headers") or {})
                else:
                    self.finder.ask(name, song["quality"])
                    self.state(True)
            else:
                raise OSError("This cannot be played here")
        except OSError as error:
            self.fail(str(error))

    def ready(self):
        fresh = not self.mpv.link
        self.mpv.start()
        if fresh:
            self.filter = self.turning = None
            self.mpv.say("set_property", "volume", self.volume)

    def play(self, address, headers):
        song = self.song
        self.ready()
        self.silent = True
        self.put_filter()
        options = {"start": "%.3f" % song["start"], "pause": "yes" if song["paused"] else "no"}
        agent = headers.get("User-Agent") if isinstance(headers, dict) else None
        if agent:
            options["user-agent"] = str(agent)
        if not address.startswith("https://"):
            # Only as sound: a list of addresses dressed up as a song is not followed.
            options["demuxer"] = "lavf"
        self.mpv.say("set_property", "pause", song["paused"])
        serial = song["id"]

        def opened(answer):
            data = answer.get("data")
            if isinstance(data, dict) and self.song is song and song["id"] == serial:
                self.entry = data.get("playlist_entry_id", -1)
        self.mpv.say("loadfile", address, "replace", -1, options, then=opened)
        self.state(True)

    def fail(self, text):
        song = self.song
        self.song, self.loaded = None, False
        self.tell(t="error", id=song["id"] if song else 0, uri=song["uri"] if song else "", text=text)
        self.state(True)

    # --- the equalizer
    def equalize(self, asked):
        bands = asked.get("bands")
        self.on = asked.get("on") is True
        self.preamp = db(asked.get("preamp"))
        self.bands = [db(one) for one in bands] if isinstance(bands, list) and len(bands) == 10 else [0.0] * 10
        self.put_filter()

    def put_filter(self):
        """A flat equalizer gets no filter. A band that moves is turned inside the filter that runs,
        also down to nothing, so the song does not stop for it. One change at a time: what is asked
        meanwhile waits, and only the newest of it is done."""
        if not self.mpv.link or self.turning:
            return
        want = (self.preamp, tuple(self.bands)) if self.on and (self.preamp or any(self.bands)) else None
        have = self.filter
        if want is None and have and self.loaded:
            want = FLAT
        if want == have:
            return
        turns = []
        if want is None:
            turns.append(("af", "set", ""))
        elif have is None or not self.loaded:
            turns.append(("af", "set", chain(*want)))
        else:
            if want[0] != have[0]:
                turns.append(("af-command", "eq", "volume", "%gdB" % want[0], "volume@pre"))
            turns += [("af-command", "eq", "gain", "%g" % want[1][at], "equalizer@b%d" % at) for at in range(10) if want[1][at] != have[1][at]]
        self.filter = want
        self.turning = turning = {"left": len(turns), "failed": False}

        def turned(answer):
            turning["left"] -= 1
            turning["failed"] |= answer.get("error") != "success"
            if turning["left"] or self.turning is not turning:
                return
            if turning["failed"] and turns[0][0] == "af-command":
                # The filter was not running yet: put it in anew.
                turning.update(left=1, failed=False)
                turns[:] = [("af", "set", chain(*want))]
                self.mpv.say(*turns[0], then=turned)
                return
            self.turning = None
            self.put_filter()
        for turn in list(turns):
            self.mpv.say(*turn, then=turned)

    # --- what mpv says
    def hear(self, news):
        kind = news.get("event")
        if kind is None:
            then = self.mpv.waiting.pop(news.get("request_id"), None)
            if then:
                then(news)
        elif kind == "property-change":
            self.learn(news.get("name"), news.get("data"))
        elif kind == "file-loaded" and self.song:
            self.loaded, self.buffering = True, False
            self.state(True)
        elif kind == "playback-restart" and self.song and self.loaded and self.silent:
            self.silent = False
            self.state(True)
        elif kind == "end-file" and self.song and news.get("playlist_entry_id") == self.entry:
            self.ended(news)

    def learn(self, name, value):
        if name == "duration":
            self.length = number(value, 0, 1e7)
        elif name == "paused-for-cache":
            self.buffering = value is True
        elif name == "audio-bitrate":
            # Every quarter of a second another number; whole steps of 8 are plenty.
            self.rate = int(round(number(value, 0, 1e8) / 8000)) * 8
            return
        elif name == "audio-params":
            self.sound = value if isinstance(value, dict) else {}
        else:
            return
        if self.song and self.loaded:
            self.state()

    def ended(self, news):
        song, why = self.song, news.get("reason")
        if why in ("stop", "redirect"):
            return
        streamed = bool(video_id(song["uri"]))
        # The address ran out, or the line broke before the end: once more from there.
        early = streamed and why == "eof" and self.length > 0 and self.at < self.length - 6
        if streamed and (why == "error" or early) and song["tries"] < 1:
            song["tries"] += 1
            song["start"], song["paused"] = self.at, self.paused
            self.loaded = False
            self.finder.forget(video_id(song["uri"]))
            self.open()
        elif why == "eof" and not early:
            self.song, self.loaded = None, False
            self.at = self.length
            self.tell(t="eof", id=song["id"])
        else:
            self.fail("This file cannot be played" if not streamed else "YouTube stopped sending this one")

    def tick(self):
        if self.song and self.loaded and not self.paused and time.monotonic() - self.asked >= TICK_S - 0.01:
            self.asked = time.monotonic()
            song = self.song

            def told(answer):
                if self.song is song and self.loaded and isinstance(answer.get("data"), (int, float)):
                    self.at = max(0.0, float(answer["data"]))
                    if self.at > song["start"] + 0.2:
                        self.silent = False
                    self.state()
            self.mpv.say("get_property", "time-pos", then=told)

    def run(self, source):
        ways, left = selectors.DefaultSelector(), b""
        ways.register(source, selectors.EVENT_READ, "in")
        ways.register(self.wake_r, selectors.EVENT_READ, "wake")
        link = None
        try:
            while True:
                if self.mpv.link is not link:
                    if link:
                        try: ways.unregister(link)
                        except (KeyError, ValueError): pass
                    link = self.mpv.link
                    if link:
                        ways.register(link, selectors.EVENT_READ, "mpv")
                busy = self.song and self.loaded and not self.paused
                if link:
                    ways.modify(link, selectors.EVENT_READ | (selectors.EVENT_WRITE if self.mpv.unsent else 0), "mpv")
                for key, _ in ways.select(TICK_S if busy else None):
                    if key.data == "in":
                        data = os.read(source, 65536)
                        if not data:
                            return
                        *lines, left = (left + data).split(b"\n")
                        for line in lines:
                            self.take(line)
                    elif key.data == "wake":
                        os.read(self.wake_r, 4096)
                        while not self.news.empty():
                            self.arrived(self.news.get())
                    elif self.mpv.link is link and link:
                        self.mpv.send()
                        news = self.mpv.read()
                        if news is None:
                            self.mpv.stop()
                            if self.song:
                                self.fail("mpv stopped")
                            break
                        for one in news:
                            self.hear(one)
                self.tick()
        finally:
            self.finder.stop()
            self.mpv.stop()

    def arrived(self, news):
        song = self.song
        if not song or self.loaded or (video_id(song["uri"]), song["quality"]) != news["key"]:
            return
        if news["found"]:
            self.open()
        else:
            self.fail(news["problem"])


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    with_parent()

    def out(news):
        try:
            sys.stdout.write(json.dumps(news) + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            os._exit(0)
    Player(out).run(sys.stdin.fileno())


if __name__ == "__main__":
    main()
