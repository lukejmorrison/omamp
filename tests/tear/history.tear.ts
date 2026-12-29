import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { createInterface, type Interface } from "node:readline";
import { assert, choice, expect, host, test, type Choice } from "@anomaly/tear/mbt";
import { loadQmlJs } from "./qml_js";

interface ListenEvent {
  event_key: string;
  track_id: string;
  listened_ms: number;
  duration_ms: number;
  started_at: number;
  ended_at: number;
  title?: string;
  artist?: string;
  album?: string;
}

interface ListenState {
  one: unknown;
  parked: unknown;
  parkedAt: number;
  at: number;
  was: boolean;
  serial: number;
}

const Listen = loadQmlJs<{
  CAP: number;
  GRACE: number;
  STALE: number;
  BLIP: number;
  enough(length: number): number;
  fresh(): ListenState;
  move(state: ListenState, now: number, seen: Record<string, unknown>): ListenEvent[];
  close(state: ListenState): ListenEvent[];
}>("skin/Listen.js", ["CAP", "GRACE", "STALE", "BLIP", "enough", "fresh", "move", "close"]);

const TRACKS = [
  { id: "TRACK00000000000000001", title: "Slow Nights", artist: "Tomoko Aran", album: "Fuyu-Kukan", length: 180000 },
  { id: "TRACK00000000000000002", title: "Slow Nights (2011 Remaster)", artist: "Tomoko Aran, Guest", album: "Best", length: 180000 },
  { id: "TRACK00000000000000003", title: "Bay City Interlude", artist: "Junko Yagami", album: "Communication", length: 4000 },
  { id: "TRACK00000000000000004", title: "Midnight Ramune", artist: "Neon Street", album: "Night Mart", length: 0 },
] as const;

type TrackSpec = (typeof TRACKS)[number];

class PyWorker {
  private proc: ChildProcessWithoutNullStreams;
  private rl: Interface;
  private queue: Array<{ resolve: (v: any) => void; reject: (e: Error) => void }> = [];

  constructor(dbPath: string) {
    this.proc = spawn("python3", [resolve(import.meta.dir, "history_worker.py"), dbPath], {
      stdio: ["pipe", "pipe", "pipe"],
    });
    this.rl = createInterface({ input: this.proc.stdout });
    this.rl.on("line", (line) => {
      const next = this.queue.shift();
      if (!next) return;
      try {
        next.resolve(JSON.parse(line));
      } catch (err) {
        next.reject(err instanceof Error ? err : new Error(String(err)));
      }
    });
  }

  call(req: Record<string, unknown>): Promise<{ ok: boolean; out?: any; error?: string }> {
    return new Promise((resolveFn, rejectFn) => {
      this.queue.push({ resolve: resolveFn, reject: rejectFn });
      this.proc.stdin.write(JSON.stringify(req) + "\n");
    });
  }

  close(): void {
    try {
      this.rl.close();
      this.proc.stdin.end();
      this.proc.kill("SIGTERM");
    } catch {
      // ignore
    }
  }
}

interface AppInstance {
  dir: string;
  dbPath: string;
  workers: [PyWorker, PyWorker];
  listen: ListenState;
  nowMs: number;
  currentTrack: TrackSpec | null;
  playing: boolean;
  placeMs: number;
  lastEvents: ListenEvent[];
  maxPossibleListenedMs: number;
  errors: string[];
  bug?: string;
}

type Act =
  | { op: "tick"; dt: number; mode: "advance" | "stall" | "loop_start" | "scrub_fwd" | "zero" }
  | { op: "switch"; idx: number; playing: boolean }
  | { op: "toggle_play" }
  | { op: "quit" }
  | { op: "rate"; idx: number; rating: number }
  | { op: "replay_last"; deltaMs: number };

interface Snap {
  tracks: Array<{
    track_id: string;
    play_count: number;
    skip_count: number;
    total_listened_ms: number;
    rating: number;
    norm_key: string;
  }>;
  plays: Array<{
    id: number;
    track_id: string;
    started_at: number;
    ended_at: number;
    listened_ms: number;
    duration_ms: number;
    completed: number;
    skipped: number;
    event_key: string;
  }>;
  unheardIds: string[];
  statsTotal: { plays: number; skips: number; listened_ms: number };
  shelfSongs: Record<string, [number, number]>;
  maxPossibleListenedMs: number;
  errors: string[];
}

async function flushEvents(app: AppInstance, worker: PyWorker, events: ListenEvent[]): Promise<void> {
  for (const ev of events) {
    app.lastEvents.push(ev);
    if (app.lastEvents.length > 8) app.lastEvents.shift();
    const res = await worker.call({ op: "record", event: ev });
    if (!res.ok) app.errors.push(`record: ${res.error}`);
  }
}

async function runAction(app: AppInstance, a: Act, workerIdx: number): Promise<any> {
  const worker = app.workers[workerIdx % 2];
  if (a.op === "tick") {
    const prevWasPlaying = app.listen.was;
    app.nowMs += a.dt;
    if (prevWasPlaying) {
      app.maxPossibleListenedMs += Math.min(Listen.CAP, a.dt);
    }
    if (app.currentTrack && app.playing) {
      if (a.mode === "advance") {
        app.placeMs += a.dt;
        if (app.currentTrack.length > 0 && app.placeMs > app.currentTrack.length) {
          app.placeMs = app.currentTrack.length;
        }
      } else if (a.mode === "loop_start") {
        app.placeMs = 500;
      } else if (a.mode === "scrub_fwd") {
        app.placeMs += 45000;
      } else if (a.mode === "zero") {
        app.placeMs = 0;
      }
      // stall leaves placeMs unchanged
    }
    const seen = app.currentTrack
      ? {
          id: app.currentTrack.id,
          playing: app.playing,
          place: app.placeMs,
          length: app.currentTrack.length,
          song: {
            title: app.currentTrack.title,
            artist: app.currentTrack.artist,
            album: app.currentTrack.album,
          },
        }
      : { id: "", playing: false, place: 0, length: 0 };
    const events = Listen.move(app.listen, app.nowMs, seen);
    await flushEvents(app, worker, events);
    return { emitted: events.length };
  }

  if (a.op === "switch") {
    const prevWasPlaying = app.listen.was;
    app.nowMs += 800;
    if (prevWasPlaying) app.maxPossibleListenedMs += 800;
    app.currentTrack = a.idx >= 0 ? TRACKS[a.idx] : null;
    app.playing = a.idx >= 0 ? a.playing : false;
    app.placeMs = 0;
    const seen = app.currentTrack
      ? {
          id: app.currentTrack.id,
          playing: app.playing,
          place: 0,
          length: app.currentTrack.length,
          song: {
            title: app.currentTrack.title,
            artist: app.currentTrack.artist,
            album: app.currentTrack.album,
          },
        }
      : { id: "", playing: false, place: 0, length: 0 };
    const events = Listen.move(app.listen, app.nowMs, seen);
    await flushEvents(app, worker, events);
    return { switchedTo: app.currentTrack?.id ?? null, emitted: events.length };
  }

  if (a.op === "toggle_play") {
    const prevWasPlaying = app.listen.was;
    app.nowMs += 600;
    if (prevWasPlaying) app.maxPossibleListenedMs += 600;
    app.playing = !app.playing;
    const seen = app.currentTrack
      ? {
          id: app.currentTrack.id,
          playing: app.playing,
          place: app.placeMs,
          length: app.currentTrack.length,
          song: {
            title: app.currentTrack.title,
            artist: app.currentTrack.artist,
            album: app.currentTrack.album,
          },
        }
      : { id: "", playing: false, place: 0, length: 0 };
    const events = Listen.move(app.listen, app.nowMs, seen);
    await flushEvents(app, worker, events);
    return { playing: app.playing, emitted: events.length };
  }

  if (a.op === "quit") {
    const events = Listen.close(app.listen);
    app.playing = false;
    await flushEvents(app, worker, events);
    return { closedEmitted: events.length };
  }

  if (a.op === "rate") {
    const t = TRACKS[a.idx];
    const res = await worker.call({
      op: "rate",
      song: { track_id: t.id, title: t.title, artist: t.artist, album: t.album, duration_ms: t.length },
      rating: a.rating,
      note: `r${a.rating}`,
    });
    if (!res.ok) app.errors.push(`rate: ${res.error}`);
    return { rated: t.id, rating: a.rating };
  }

  if (a.op === "replay_last") {
    const last = app.lastEvents[app.lastEvents.length - 1];
    if (!last) return { skipped: true };
    const grown = Math.max(0, last.listened_ms + a.deltaMs);
    if (a.deltaMs > 0) app.maxPossibleListenedMs += a.deltaMs;
    const ev = {
      ...last,
      listened_ms: grown,
      ended_at: a.deltaMs > 0 ? last.ended_at + Math.ceil(a.deltaMs / 1000) : last.ended_at,
      // Planted bug mode: mutate event_key to break idempotency and verify tear catches double-counts!
      event_key: app.bug === "break-idempotency" ? `${last.event_key}:dup` : last.event_key,
    };
    const res = await worker.call({ op: "record", event: ev });
    if (!res.ok) app.errors.push(`replay: ${res.error}`);
    return { replayed: ev.event_key, res: res.out };
  }

  return null;
}

const historyHost = host<AppInstance, Act, any, Snap>({
  open: (ctx) => {
    const dir = mkdtempSync(join(tmpdir(), "tear-omahist-"));
    const dbPath = join(dir, "history.db");
    return {
      dir,
      dbPath,
      workers: [new PyWorker(dbPath), new PyWorker(dbPath)],
      listen: Listen.fresh(),
      nowMs: 1_700_000_000_000,
      currentTrack: null,
      playing: false,
      placeMs: 0,
      lastEvents: [],
      maxPossibleListenedMs: 0,
      errors: [],
      bug: ctx.bug,
    };
  },
  act: (app, a) => runAction(app, a, 0),
  round: (app, actions) =>
    Promise.all(actions.map((a, idx) => runAction(app, a, idx))),
  observe: async (app) => {
    const [insp, unh, st, sh] = await Promise.all([
      app.workers[0].call({ op: "inspect" }),
      app.workers[1].call({
        op: "unheard",
        songs: TRACKS.map((t) => ({
          id: t.id,
          name: t.title,
          artist: t.artist,
        })),
      }),
      app.workers[0].call({ op: "stats" }),
      app.workers[1].call({ op: "shelf" }),
    ]);
    if (!insp.ok) app.errors.push(`inspect: ${insp.error}`);
    if (!unh.ok) app.errors.push(`unheard: ${unh.error}`);
    if (!st.ok) app.errors.push(`stats: ${st.error}`);
    if (!sh.ok) app.errors.push(`shelf: ${sh.error}`);
    return {
      tracks: insp.out?.tracks ?? [],
      plays: insp.out?.plays ?? [],
      unheardIds: (unh.out ?? []).map((x: any) => x.id),
      statsTotal: {
        plays: st.out?.total?.plays ?? 0,
        skips: st.out?.total?.skips ?? 0,
        listened_ms: st.out?.total?.listened_ms ?? 0,
      },
      shelfSongs: sh.out?.songs ?? {},
      maxPossibleListenedMs: app.maxPossibleListenedMs,
      errors: [...app.errors],
    };
  },
  close: (app) => {
    app.workers[0].close();
    app.workers[1].close();
    rmSync(app.dir, { recursive: true, force: true });
  },
});

export default test<Act, Record<string, never>, { hist: typeof historyHost }>({
  id: "winamp-history-wal",
  bug: "break-idempotency",
  maxSteps: 18,
  concurrency: 2,
  hosts: { hist: historyHost },
  state: () => ({}),
  choices(): Choice<Act>[] {
    return [
      choice<Act>({ op: "switch", idx: 0, playing: true }, 3),
      choice<Act>({ op: "switch", idx: 1, playing: true }, 2),
      choice<Act>({ op: "switch", idx: 2, playing: true }, 2),
      choice<Act>({ op: "switch", idx: 3, playing: true }, 2),
      choice<Act>({ op: "switch", idx: -1, playing: false }, 1),
      choice<Act>({ op: "tick", dt: 1200, mode: "advance" }, 3),
      choice<Act>({ op: "tick", dt: 4000, mode: "advance" }, 4),
      choice<Act>({ op: "tick", dt: 18000, mode: "advance" }, 2),
      choice<Act>({ op: "tick", dt: 1900000, mode: "advance" }, 2),
      choice<Act>({ op: "tick", dt: 1900000, mode: "zero" }, 2),
      choice<Act>({ op: "tick", dt: 3000, mode: "zero" }, 2),
      choice<Act>({ op: "tick", dt: 3000, mode: "stall" }, 2),
      choice<Act>({ op: "tick", dt: 2000, mode: "loop_start" }, 2),
      choice<Act>({ op: "tick", dt: 2000, mode: "scrub_fwd" }, 1),
      choice<Act>({ op: "toggle_play" }, 2),
      choice<Act>({ op: "quit" }, 1),
      choice<Act>({ op: "rate", idx: 0, rating: 5 }, 2),
      choice<Act>({ op: "rate", idx: 2, rating: 0 }, 1),
      choice<Act>({ op: "replay_last", deltaMs: 0 }, 2),
      choice<Act>({ op: "replay_last", deltaMs: 3000 }, 1),
    ];
  },
  act(w, a) {
    w.hosts.hist.send(a);
  },
  check(w) {
    const snap = w.snapshots.hist;
    assert(snap.errors.length === 0, "zero-db-errors", snap.errors.join("; "));

    // 1. Play row sanity + aggregate sum verification against tracks table
    const sums = new Map<string, { plays: number; skips: number; ms: number }>();
    let grandMs = 0;
    let grandPlays = 0;
    let grandSkips = 0;

    for (const p of snap.plays) {
      assert(!(p.completed === 1 && p.skipped === 1), "not-both-completed-and-skipped", `play ${p.id}`);
      assert(p.listened_ms >= 0, "non-negative-listened", `play ${p.id}: ${p.listened_ms}`);
      assert(p.ended_at >= p.started_at, "ordered-timestamps", `play ${p.id}`);
      // A single play cannot have listened more milliseconds than its own wall-clock span (+2s rounding slack)
      const spanMs = (p.ended_at - p.started_at) * 1000 + 2000;
      assert(
        p.listened_ms <= spanMs,
        "play-listened-within-span",
        `play ${p.id} (${p.event_key}): listened ${p.listened_ms}ms > span ${spanMs}ms (started=${p.started_at}, ended=${p.ended_at})`,
      );
      const acc = sums.get(p.track_id) ?? { plays: 0, skips: 0, ms: 0 };
      acc.plays += p.completed;
      acc.skips += p.skipped;
      acc.ms += p.listened_ms;
      sums.set(p.track_id, acc);
      grandMs += p.listened_ms;
      grandPlays += p.completed;
      grandSkips += p.skipped;
    }

    for (const t of snap.tracks) {
      const acc = sums.get(t.track_id) ?? { plays: 0, skips: 0, ms: 0 };
      expect(t.play_count, "track-play-count-matches-plays").toEqual(acc.plays);
      expect(t.skip_count, "track-skip-count-matches-plays").toEqual(acc.skips);
      expect(t.total_listened_ms, "track-ms-matches-plays").toEqual(acc.ms);
      if (t.play_count > 0 || t.rating > 0) {
        expect(snap.shelfSongs[t.track_id], "shelf-matches-track").toEqual([t.play_count, t.rating]);
      }
    }

    // 2. Time conservation: recorded listening can never exceed capped active wall-clock time
    assert(
      grandMs <= snap.maxPossibleListenedMs,
      "time-conservation",
      `recorded ${grandMs}ms > maxPossible ${snap.maxPossibleListenedMs}ms`,
    );

    // 3. Stats totals match plays/tracks exactly
    expect(snap.statsTotal.plays, "stats-plays-match").toEqual(grandPlays);
    expect(snap.statsTotal.skips, "stats-skips-match").toEqual(grandSkips);
    expect(snap.statsTotal.listened_ms, "stats-ms-match").toEqual(grandMs);

    // 4. Unheard excludes every played/rated track AND its remaster alias (T1 <-> T2)
    const heardIds = new Set<string>();
    const heardNorms = new Set<string>();
    for (const t of snap.tracks) {
      const hasPlay = (sums.get(t.track_id)?.ms ?? 0) > 0;
      if (hasPlay || t.rating > 0) {
        heardIds.add(t.track_id);
        if (t.norm_key) heardNorms.add(t.norm_key);
      }
    }
    const seenUnheard = new Set<string>();
    for (const id of snap.unheardIds) {
      assert(!seenUnheard.has(id), "unheard-no-duplicates", id);
      seenUnheard.add(id);
      assert(!heardIds.has(id), "unheard-excludes-heard-id", id);
      const trackRow = snap.tracks.find((t) => t.track_id === id);
      if (trackRow?.norm_key) {
        assert(!heardNorms.has(trackRow.norm_key), "unheard-excludes-remaster-norm", id);
      }
    }
    // Specifically verify T1/T2 remaster equivalence: if either T1 or T2 is heard, NEITHER appears in unheard!
    const t1Heard = heardIds.has(TRACKS[0].id);
    const t2Heard = heardIds.has(TRACKS[1].id);
    if (t1Heard || t2Heard) {
      assert(!seenUnheard.has(TRACKS[0].id), "remaster-excludes-t1", "T1 leaked into unheard");
      assert(!seenUnheard.has(TRACKS[1].id), "remaster-excludes-t2", "T2 leaked into unheard");
    }
  },
});
