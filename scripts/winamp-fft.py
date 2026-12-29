#!/usr/bin/env python3
"""What is playing, as numbers for the visualizers: one short line of JSON about 30 times a second.

It only listens, to the monitor of the default output, through `parec`. It changes no device, volume or
route, keeps no sound and writes none. Each line:
  b  32 bands, low to high, 0 to 1      m  19 bands for the main window, 0 to 1
  w  48 points of the wave, -1 to 1     e  loudness, 0 to 1     bass, mid, treble  0 to 1
  kick, snare  0, and for the one line a drum is hit in, how hard, to 1     flux  how much is new, 0 to 1
A word on standard input says how much is wanted: "all"; "bars", without the drums and the wave (they
come as 0); or "strip", the same ten times a second, for the rolled-up player.
Ends when its reader goes away, on SIGTERM, or when there is no sound server; parec always ends with it.
  winamp-fft.py            listen
  winamp-fft.py --stdin    read s16le mono 22050 Hz from standard input instead (tests)"""
import array, cmath, ctypes, json, math, os, select, signal, stat, subprocess, sys, time

RATE, SIZE, HOP = 22050, 1024, 735
HALF = SIZE // 2
PAREC = ["parec", "--format=s16le", "--channels=1", f"--rate={RATE}", "--latency-msec=25", "--device=@DEFAULT_MONITOR@",
         "--client-name=omAmp", "--stream-name=Visualizer"]
QUIET = 1e-4
WINDOW = [0.5 - 0.5 * math.cos(2 * math.pi * i / SIZE) for i in range(SIZE)]
BITS = HALF.bit_length() - 1
ORDER = [int(format(i, f"0{BITS}b")[::-1], 2) for i in range(HALF)]
TURN = [cmath.exp(-2j * math.pi * k / HALF) for k in range(HALF // 2)]
SPLIT = [cmath.exp(-2j * math.pi * k / SIZE) for k in range(HALF)]


def spectrum(samples):
    """Loudness of each of the 512 steps of 21.5 Hz: a radix-2 FFT of the real samples, two to a complex number."""
    z = [complex(samples[2 * i] * WINDOW[2 * i], samples[2 * i + 1] * WINDOW[2 * i + 1]) for i in ORDER]
    half = 1
    while half < HALF:
        step, leap = HALF // (2 * half), 2 * half
        for k in range(half):
            turn = TURN[k * step]
            for i in range(k, HALF, leap):
                low, high = z[i], z[i + half] * turn
                z[i], z[i + half] = low + high, low - high
        half *= 2
    out = [0.0] * HALF
    for k in range(1, HALF):
        a, b = z[k], z[HALF - k].conjugate()
        out[k] = abs((a + b) / 2 + SPLIT[k] * (a - b) / 2j) / (SIZE / 4)
    return out


def edges(count, low=45.0, high=10000.0):
    """Band borders at even musical distances. Low bands narrower than a step of the FFT are read between steps."""
    marks = [low * (high / low) ** (i / count) * SIZE / RATE for i in range(count + 1)]
    return list(zip(marks, marks[1:]))


def bands(power, spans):
    out = []
    for a, b in spans:
        first, last = math.ceil(a), math.floor(b)
        if last < first:
            middle = (a + b) / 2
            i = int(middle)
            out.append(power[i] + (power[min(i + 1, HALF - 1)] - power[i]) * (middle - i))
        else:
            out.append(max(power[first:min(last, HALF - 1) + 1]))
    return out


class Drum:
    """Hears a drum by what is new in its part of the sound: a jump well above how much that part has been
    changing for the last second. A held note, a hum or steady noise does not jump."""

    def __init__(self, low, high, least):
        self.first, self.last = max(1, math.ceil(low * SIZE / RATE)), math.floor(high * SIZE / RATE)
        self.least, self.before, self.past, self.rest = least, None, [], 0
        self.loud = []

    def read(self, power, top):
        part = power[self.first:self.last + 1]
        now = [math.log1p(12 * v / top) for v in part]
        loud, was = math.sqrt(sum(v * v for v in part)), sorted(self.loud)
        self.loud = (self.loud + [loud])[-6:]
        # And louder as a whole, not one note giving way to another.
        jumped = not was or loud > 0.3 * top and loud > 1.45 * was[len(was) // 2]
        before, self.before = self.before, now
        if before is None:
            return 0.0, 0.0
        new = sum(max(0.0, a - b) for a, b in zip(now, before)) / len(now)
        past = self.past
        usual = sorted(past)[len(past) // 2] if past else 0.0
        spread = sum(abs(v - usual) for v in past) / len(past) if past else 0.0
        self.past = (past + [new])[-36:]
        self.rest = max(0, self.rest - 1)
        bar = max(self.least, usual * 1.5 + spread * 1.6)
        if new <= bar or self.rest or not jumped:
            return 0.0, new
        self.rest = 3
        return min(1.0, 0.45 + 0.55 * (new - bar) / (1.2 * self.least + bar)), new


class Meter:
    """Turns samples into steady, musical levels: quick up, slow down, and loud and soft songs alike."""

    def __init__(self):
        self.spans32, self.spans19 = edges(32), edges(19)
        self.b, self.m, self.e, self.three = [0.0] * 32, [0.0] * 19, 0.0, [0.0] * 3
        self.top = 0.05
        self.low, self.high, self.loudest = Drum(45, 160, 0.3), Drum(1500, 5500, 0.2), [0.004, 0.004]

    def ease(self, old, new):
        return old + (new - old) * (self.up if new > old else self.down)

    def read(self, samples, steps=1, drums=True):
        """`steps`: how many readings' time has gone by since the last one."""
        self.up, self.down = 1 - 0.28 ** steps, 1 - 0.78 ** steps
        rms = math.sqrt(sum(s * s for s in samples) / SIZE)
        power = spectrum(samples)
        raw32, raw19 = bands(power, self.spans32), bands(power, self.spans19)
        # High notes carry less power than low ones; lift them so the right side dances too.
        raw32 = [v * (1 + 3.2 * i / 31) for i, v in enumerate(raw32)]
        raw19 = [v * (1 + 3.2 * i / 18) for i, v in enumerate(raw19)]
        peak = max(raw32)
        self.top = max(peak, self.top * 0.995 ** steps, 0.004)

        def level(v):
            # The loudest recent band is full; 42 decibels below it is nothing.
            return max(0.0, min(1.0, 1 + 20 * math.log10(max(v, 1e-9) / self.top) / 42)) ** 1.35 if rms > QUIET else 0.0
        self.b = [self.ease(o, level(v)) for o, v in zip(self.b, raw32)]
        self.m = [self.ease(o, level(v)) for o, v in zip(self.m, raw19)]
        thirds = [sum(self.b[a:z]) / (z - a) for a, z in ((0, 9), (9, 21), (21, 32))]
        self.three = thirds
        self.e = self.ease(self.e, min(1.0, sum(self.b) / 32 * 1.5) if rms > QUIET else 0.0)
        kick = snare = flux = 0.0
        if rms > QUIET and drums:
            hits = []
            for i, drum in enumerate((self.low, self.high)):
                self.loudest[i] = max(max(power[drum.first:drum.last + 1]), self.loudest[i] * 0.995, 0.004 - 0.002 * i)
                hits.append(drum.read(power, self.loudest[i]))
            (kick, a), (snare, b) = hits
            flux = min(1.0, (a + b) / 2.4)
        else:
            self.low.before = self.high.before = None
        return dict(b=[round(v, 3) for v in self.b], m=[round(v, 3) for v in self.m], w=self.wave(samples) if drums else [0] * 48,
                    e=round(self.e, 3), bass=round(thirds[0], 3), mid=round(thirds[1], 3), treble=round(thirds[2], 3),
                    kick=round(kick, 3), snare=round(snare, 3), flux=round(flux, 3))

    @staticmethod
    def wave(samples):
        """48 points from a rising zero crossing on, so a steady note stands still."""
        span = 480
        start = 0
        for i in range(1, SIZE - span):
            if samples[i - 1] < 0 <= samples[i]:
                start = i
                break
        part = samples[start:start + span]
        most = max(0.06, max(abs(s) for s in part))
        return [round(max(-1.0, min(1.0, sum(part[i * 10:i * 10 + 10]) / 10 / most)), 3) for i in range(48)]


def die_with_parent():
    try:
        ctypes.CDLL(None).prctl(1, signal.SIGKILL)
    except Exception:
        pass


def default_output():
    try:
        return subprocess.run(["pactl", "get-default-sink"], capture_output=True, text=True, timeout=2).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


class Source:
    def __init__(self, from_stdin):
        self.child = None
        self.stdin = from_stdin
        self.sink = ""
        self.open()

    def open(self):
        self.close()
        if self.stdin:
            self.fd = 0
            return
        self.sink = default_output()
        self.child = subprocess.Popen(PAREC, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, preexec_fn=die_with_parent)
        self.fd = self.child.stdout.fileno()

    def moved(self):
        """The person switched to headphones or back: the old output has gone silent."""
        now = "" if self.stdin else default_output()
        return now != "" and now != self.sink

    def close(self):
        child, self.child = self.child, None
        if not child:
            return
        child.terminate()
        try:
            child.wait(1)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()
        child.stdout.close()


def listen(source, out):
    meter, held = Meter(), bytearray()
    watch = select.poll()
    watch.register(out, 0)                     # only tells when the reader is gone
    watch.register(source.fd, select.POLLIN)
    heard = asked = time.monotonic()
    # Somebody may say how much is wanted; a terminal or a closed input says nothing.
    talks, steps, drums = not source.stdin and stat.S_ISFIFO(os.fstat(0).st_mode) | stat.S_ISSOCK(os.fstat(0).st_mode), 1, True
    if talks:
        watch.register(0, select.POLLIN)
    while True:
        for fd, event in watch.poll(1000):
            if fd == out:
                return 0
            if talks and fd == 0:
                said = os.read(0, 256).split()
                if not said:
                    watch.unregister(0)
                    talks = False
                else:
                    steps, drums = {b"bars": (1, False), b"strip": (3, False)}.get(said[-1], (1, True))
                continue
            chunk = os.read(source.fd, 65536) if event & (select.POLLIN | select.POLLHUP) else b""
            if not chunk:
                return 0 if source.stdin else 1
            held += chunk
        now = time.monotonic()
        if not source.stdin and len(held) > (SIZE + (steps + 1) * HOP) * 2:
            # Late: show what is heard now, not what was heard before.
            del held[:(len(held) - SIZE * 2) // 2 * 2]
        while len(held) >= SIZE * 2:
            samples = array.array("h", bytes(held[:SIZE * 2]))
            del held[:HOP * 2 * steps]
            if sys.byteorder == "big":
                samples.byteswap()
            samples = [s / 32768 for s in samples]
            if max(samples) - min(samples) > QUIET * 2:
                heard = now
            os.write(out, (json.dumps(meter.read(samples, steps, drums), separators=(",", ":")) + "\n").encode())
        if now - heard > 3 and now - asked > 4:
            asked = now
            if source.moved():
                watch.unregister(source.fd)
                source.open()
                watch.register(source.fd, select.POLLIN)
                held.clear()


def main():
    for one in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(one, lambda *_: sys.exit(0))
    source = None
    try:
        source = Source("--stdin" in sys.argv[1:])
        return listen(source, 1)
    except (BrokenPipeError, ConnectionResetError):
        return 0
    except OSError as error:
        print("visualizer:", error.strerror or error, file=sys.stderr)
        return 1
    finally:
        if source:
            source.close()


if __name__ == "__main__":
    code = main()
    # Nothing is left to flush to a reader that has gone.
    os._exit(code)
