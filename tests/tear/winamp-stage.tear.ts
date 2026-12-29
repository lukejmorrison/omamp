import { spawn, spawnSync, type ChildProcess } from "node:child_process";
import { cpSync, mkdtempSync, rmSync } from "node:fs";
import { createServer, type Server, type Socket } from "node:net";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { createInterface, type Interface } from "node:readline";
import { assert, choice, expect, host, test, type Choice } from "@anomaly/tear/mbt";

const REPO_ROOT = resolve(import.meta.dir, "../..");

type LyricsStatus = "synced" | "plain" | "instrumental" | "none" | "loading" | "error" | "missing";

type Act =
  | { op: "set_lyrics"; status: LyricsStatus; noTrack?: boolean }
  | { op: "pick"; mode: "lyrics" | "lyrics-vis" | "vis" }
  | { op: "show_vis"; picture: "milkdrop" | "horizon" | "spectrum" | "wire" | "scope" | "rain" }
  | { op: "turn_vis"; way: 1 | -1 }
  | { op: "resize"; width: number }
  | { op: "toggle_shade" }
  | { op: "toggle_full" }
  | { op: "cycle_repeat" }
  | { op: "toggle_shuffle" }
  | { op: "remote_confirm"; repeatMode?: string; shuffle?: boolean }
  | { op: "op_failed" }
  | { op: "cold_wake"; restoredRepeat: "off" | "context" | "track" }
  | { op: "radio_repeat_loop" };

interface Snap {
  status: LyricsStatus;
  title: string;
  wish: string;
  mode: string;
  picture: string;
  canLyrics: boolean;
  canKaraoke: boolean;
  canVis: boolean;
  karaokeVisible: boolean;
  viewVisible: boolean;
  visualVisible: boolean;
  shaded: boolean;
  full: boolean;
  width: number;
  shownRepeat: string;
  actualRepeat: string;
  pendingRepeat: string;
  shownShuffle: boolean;
  actualShuffle: boolean;
  pendingShuffle: number;
  localRepeatActive: boolean;
  seekZeroCount: number;
  playbackRefreshes: number;
  ledInkLum: number;
}

interface QmlSession {
  dir: string;
  proc: ChildProcess;
  server: Server;
  sock: Socket;
  rl: Interface;
  queue: Array<{ resolve: (v: { ok: boolean; reply: any; snap: Snap }) => void; reject: (e: Error) => void }>;
  lastSnap: Snap | null;
}

const sharedSessions = new Map<string, Promise<QmlSession>>();

function startSession(bugKey: string): Promise<QmlSession> {
  return new Promise((resolveSession, rejectSession) => {
    const dir = mkdtempSync(join(tmpdir(), "tear-winamp-qml-"));
    const sockPath = join(dir, "bridge.sock");

    spawnSync("mkdir", ["-p", join(dir, "plugin"), join(dir, "cfg"), join(dir, "state")], { stdio: "ignore" });
    cpSync("/usr/share/omarchy/shell/Commons", join(dir, "Commons"), { recursive: true });
    cpSync("/usr/share/omarchy/shell/Ui", join(dir, "Ui"), { recursive: true });
    cpSync(join(REPO_ROOT, "skin"), join(dir, "plugin/skin"), { recursive: true });
    cpSync(join(REPO_ROOT, "Api.js"), join(dir, "plugin/Api.js"));
    cpSync(join(import.meta.dir, "qml_host/shell.qml"), join(dir, "shell.qml"));
    const fakeConfig = join(dir, "cfg");
    const fakeState = join(dir, "state");

    let stderrBuf = "";
    let proc: ChildProcess | null = null;
    const server = createServer((sock) => {
      const rl = createInterface({ input: sock });
      const queue: QmlSession["queue"] = [];
      rl.on("line", (line) => {
        const next = queue.shift();
        if (!next) return;
        try {
          next.resolve(JSON.parse(line));
        } catch (err) {
          next.reject(err instanceof Error ? err : new Error(String(err)));
        }
      });
      const session: QmlSession = { dir, proc: proc!, server, sock, rl, queue, lastSnap: null };
      process.once("exit", () => {
        try { sock.write("__QUIT__\n"); } catch {}
        try { server.close(); } catch {}
        try { proc?.kill("SIGTERM"); } catch {}
        try { rmSync(dir, { recursive: true, force: true }); } catch {}
      });
      resolveSession(session);
    });

    const timeout = setTimeout(() => {
      try { server.close(); } catch {}
      try { proc?.kill("SIGTERM"); } catch {}
      rejectSession(new Error(`Quickshell offscreen host failed to connect within 10s. stderr:\n${stderrBuf}`));
    }, 10000);

    server.listen(sockPath, () => {
      const env: Record<string, string> = {
        ...(process.env as Record<string, string>),
        QT_QPA_PLATFORM: "offscreen",
        XDG_CONFIG_HOME: fakeConfig,
        XDG_STATE_HOME: fakeState,
        TEAR_SOCK: sockPath,
        TEAR_PLANT_BUG: bugKey === "skip-403-rollback" ? "1" : "0",
      };
      delete env.WAYLAND_DISPLAY;

      proc = spawn("qs", ["--no-color", "-p", dir], {
        env,
        stdio: ["ignore", "pipe", "pipe"],
      });
      proc.stdout?.on("data", (d) => { stderrBuf += String(d); });
      proc.stderr?.on("data", (d) => { stderrBuf += String(d); });
      proc.on("exit", (code) => {
        clearTimeout(timeout);
        rejectSession(new Error(`Quickshell exited early (${code}):\n${stderrBuf}`));
      });
    });

    server.on("connection", () => clearTimeout(timeout));
  });
}

function getOrStartSession(bugKey: string): Promise<QmlSession> {
  let p = sharedSessions.get(bugKey);
  if (!p) {
    p = startSession(bugKey);
    sharedSessions.set(bugKey, p);
  }
  return p;
}

function sendQml(session: QmlSession, req: Record<string, unknown>): Promise<{ ok: boolean; reply: any; snap: Snap }> {
  return new Promise((resolveFn, rejectFn) => {
    const timer = setTimeout(() => {
      rejectFn(new Error(`Quickshell host timeout on ${JSON.stringify(req)}`));
    }, 8000);
    session.queue.push({
      resolve: (v) => {
        clearTimeout(timer);
        session.lastSnap = v.snap;
        resolveFn(v);
      },
      reject: (e) => {
        clearTimeout(timer);
        rejectFn(e);
      },
    });
    session.sock.write(JSON.stringify(req) + "\n");
  });
}

interface State {
  prevMode: string;
  prevStatus: LyricsStatus;
  prevActionOp: string;
  explicitKaraokeWish: boolean;
}

const stageHost = host<{ session: QmlSession }, Act, any, Snap>({
  open: async (ctx) => {
    const session = await getOrStartSession(ctx.bug ?? "fixed");
    await sendQml(session, { op: "reset" });
    return { session };
  },
  act: async (app, a) => {
    const res = await sendQml(app.session, a as any);
    return res.reply;
  },
  observe: async (app) => {
    if (app.session.lastSnap) return app.session.lastSnap;
    const res = await sendQml(app.session, { op: "observe" });
    return res.snap;
  },
});

export default test<Act, State, { stage: typeof stageHost }>({
  id: "winamp-stage-and-toggles",
  bug: "skip-403-rollback",
  maxSteps: 16,
  hosts: { stage: stageHost },
  state: () => ({
    prevMode: "vis",
    prevStatus: "synced",
    prevActionOp: "",
    explicitKaraokeWish: false,
  }),
  choices(): Choice<Act>[] {
    return [
      choice<Act>({ op: "set_lyrics", status: "synced" }, 3),
      choice<Act>({ op: "set_lyrics", status: "plain" }, 3),
      choice<Act>({ op: "set_lyrics", status: "instrumental" }, 2),
      choice<Act>({ op: "set_lyrics", status: "none" }, 2),
      choice<Act>({ op: "set_lyrics", status: "none", noTrack: true }, 1),
      choice<Act>({ op: "set_lyrics", status: "loading" }, 2),
      choice<Act>({ op: "set_lyrics", status: "error" }, 1),
      choice<Act>({ op: "set_lyrics", status: "missing" }, 1),
      choice<Act>({ op: "pick", mode: "lyrics" }, 3),
      choice<Act>({ op: "pick", mode: "lyrics-vis" }, 3),
      choice<Act>({ op: "pick", mode: "vis" }, 2),
      choice<Act>({ op: "show_vis", picture: "horizon" }, 2),
      choice<Act>({ op: "show_vis", picture: "milkdrop" }, 2),
      choice<Act>({ op: "turn_vis", way: 1 }, 2),
      choice<Act>({ op: "resize", width: 340 }, 1),
      choice<Act>({ op: "resize", width: 560 }, 1),
      choice<Act>({ op: "resize", width: 1200 }, 1),
      choice<Act>({ op: "toggle_shade" }, 1),
      choice<Act>({ op: "toggle_full" }, 1),
      choice<Act>({ op: "cycle_repeat" }, 2),
      choice<Act>({ op: "toggle_shuffle" }, 2),
      choice<Act>({ op: "remote_confirm", repeatMode: "context", shuffle: true }, 1),
      choice<Act>({ op: "op_failed" }, 2),
      choice<Act>({ op: "cold_wake", restoredRepeat: "track" }, 2),
      choice<Act>({ op: "cold_wake", restoredRepeat: "context" }, 1),
      choice<Act>({ op: "radio_repeat_loop" }, 2),
    ];
  },
  act(w, a) {
    const snap = w.snapshots.stage;
    w.state.prevMode = snap.mode;
    w.state.prevStatus = snap.status;
    w.state.prevActionOp = a.op;
    if (a.op === "pick" && a.mode === "lyrics-vis" && snap.canKaraoke) {
      w.state.explicitKaraokeWish = true;
    } else if (a.op === "pick" && a.mode !== "lyrics-vis" && (a.mode === "vis" || snap.canLyrics)) {
      w.state.explicitKaraokeWish = false;
    }
    w.hosts.stage.send(a);
  },
  reply(w, sent, reply) {
    if (sent.action.op === "radio_repeat_loop" && reply) {
      expect(reply.onState, "radio-repeat-engages-track").toEqual("track");
      expect(reply.activeOn, "radio-repeat-local-active").toEqual(true);
      expect(reply.seeks, "radio-repeat-loops-at-end").toEqual(1);
      expect(reply.offState, "radio-repeat-toggles-off").toEqual("off");
      expect(reply.activeOff, "radio-repeat-local-disabled").toEqual(false);
    }
  },
  check(w) {
    const s = w.snapshots.stage;

    // 1. NEVER light a disabled button!
    if (s.mode === "lyrics") {
      assert(s.canLyrics, "active-lyrics-must-be-enabled", `mode=lyrics while status=${s.status}`);
    }
    if (s.mode === "lyrics-vis") {
      assert(s.canKaraoke, "active-karaoke-must-be-enabled", `mode=lyrics-vis while status=${s.status}`);
    }

    // 2. Karaoke overlay NEVER visible unless status === "synced"
    if (s.karaokeVisible) {
      assert(s.status === "synced", "karaoke-only-when-synced", `karaoke visible on status=${s.status}`);
    }

    // 3. Plain lyrics: LYRICS enabled, KARAOKE disabled
    if (s.status === "plain") {
      expect(s.canLyrics, "plain-enables-lyrics").toEqual(true);
      expect(s.canKaraoke, "plain-disables-karaoke").toEqual(false);
    }

    // 4. Instrumental / none: BOTH LYRICS and KARAOKE disabled, mode falls back to vis
    if (s.status === "none" || s.status === "instrumental") {
      expect(s.canLyrics, "no-lyrics-disables-lyrics").toEqual(false);
      expect(s.canKaraoke, "no-lyrics-disables-karaoke").toEqual(false);
      expect(s.mode, "no-lyrics-falls-back-to-vis").toEqual("vis");
    }

    // 5. Clicking a visualizer while on plain-lyrics LYRICS must NOT silently arm disabled KARAOKE!
    if (
      (w.state.prevActionOp === "show_vis" || w.state.prevActionOp === "turn_vis") &&
      w.state.prevMode === "lyrics" &&
      w.state.prevStatus === "plain"
    ) {
      assert(
        s.wish !== "lyrics-vis",
        "show-vis-on-plain-must-not-arm-disabled-karaoke",
        `clicked visualizer from plain LYRICS and wish silently became ${s.wish}`,
      );
    }

    // 6. When synced returns after explicit KARAOKE preference, mode restores cleanly
    if (w.state.explicitKaraokeWish && s.status === "synced" && s.wish === "lyrics-vis") {
      expect(s.mode, "karaoke-preference-restored").toEqual("lyrics-vis");
    }

    // 7. After Spotify 403 op_failed, optimistic pending toggle state must be cleared
    if (w.state.prevActionOp === "op_failed") {
      expect(s.pendingRepeat, "403-clears-pending-repeat").toEqual("");
      expect(s.pendingShuffle, "403-clears-pending-shuffle").toEqual(-1);
      expect(s.shownRepeat, "403-restores-actual-repeat").toEqual(s.actualRepeat);
      expect(s.shownShuffle, "403-restores-actual-shuffle").toEqual(s.actualShuffle);
    }

    // 8. LED/badge ink luminance must always stay visible (>= 0.35) against #000000 bezel
    assert(s.ledInkLum >= 0.34, "led-ink-always-high-contrast", `ledInkLum=${s.ledInkLum}`);
  },
});
