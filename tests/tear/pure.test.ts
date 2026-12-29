import { expect } from "bun:test";
import { gen, property } from "@anomaly/tear/pbt";
import { propTest } from "@anomaly/tear/pbt/bun";
import { loadQmlJs } from "./qml_js";
import { runHistoryPy } from "./py_bridge";

interface LrcLine {
  time: number;
  text: string;
}

const Lrc = loadQmlJs<{
  parse(source: string): LrcLine[];
  plain(source: string): LrcLine[];
  lineAt(lines: LrcLine[], seconds: number): number;
  sung(lines: LrcLine[], at: number, now: number): number;
  after(lines: LrcLine[], at: number): number;
}>("skin/Lrc.js", ["parse", "plain", "lineAt", "sung", "after"]);

const lrcStampGen = gen
  .tuple(
    gen.int({ min: 0, max: 0 }),
    gen.int({ min: 0, max: 6 }),
    gen.constantFrom(0, 25, 50, 75),
  )
  .map(
    ([m, s, cs]) =>
      `[${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}.${String(cs).padStart(2, "0")}]`,
  );

const lrcWordGen = gen.constantFrom(
  "",
  "Slow nights",
  "真夜中のラムネ",
  "Say it slow <00:01.20> now",
  "   spaced   words  ",
  "♪",
);

const lrcLineGen = gen.oneOf(
  gen.tuple(lrcStampGen, lrcWordGen).map(([ts, w]) => `${ts} ${w}`),
  gen.tuple(lrcStampGen, lrcStampGen, lrcWordGen).map(([a, b, w]) => `${a}${b}${w}`),
  gen.constantFrom(-1000, -500, 0, 500, 1000).map((ms) => `[offset:${ms}]`),
  gen.constantFrom("", "plain text without stamp", "[ar:Tomoko Aran]"),
);

const lrcDocGen = gen
  .array(lrcLineGen, { minLength: 0, maxLength: 10 })
  .map((rows) => rows.join("\n"));

propTest(
  "Lrc.parse invariants, lineAt linear equivalence, sung monotonicity, after contract",
  property(
    lrcDocGen,
    gen.int({ min: -4, max: 28 }).map((q) => q / 4),
    gen.int({ min: 0, max: 20 }).map((q) => q / 4),
    (doc, probeSec, deltaSec, cx) => {
      const lines = Lrc.parse(doc);
      cx.collect(lines.length === 0 ? "empty" : lines.length < 5 ? "short" : "multi");

      expect(lines.length).toBeLessThanOrEqual(800);
      // Sorted, non-negative, no leading/trailing/consecutive empty lines
      if (lines.length > 0) {
        expect(lines[0].text).not.toBe("");
        expect(lines[lines.length - 1].text).not.toBe("");
      }
      for (let i = 0; i < lines.length; i++) {
        expect(Number.isFinite(lines[i].time)).toBe(true);
        expect(lines[i].time).toBeGreaterThanOrEqual(0);
        if (i > 0) {
          expect(lines[i].time).toBeGreaterThanOrEqual(lines[i - 1].time);
          expect(lines[i].text === "" && lines[i - 1].text === "").toBe(false);
        }
      }

      // lineAt must exactly match ground-truth linear scan
      let expectedIdx = -1;
      for (let i = 0; i < lines.length; i++) {
        if (lines[i].time <= probeSec) expectedIdx = i;
      }
      expect(Lrc.lineAt(lines, probeSec)).toBe(expectedIdx);

      // sung must be finite in [0, 1] and monotonically non-decreasing in time
      if (expectedIdx >= 0) {
        const p1 = Lrc.sung(lines, expectedIdx, probeSec);
        const p2 = Lrc.sung(lines, expectedIdx, probeSec + deltaSec);
        expect(Number.isFinite(p1)).toBe(true);
        expect(Number.isFinite(p2)).toBe(true);
        expect(p1).toBeGreaterThanOrEqual(0);
        expect(p1).toBeLessThanOrEqual(1);
        expect(p2).toBeGreaterThanOrEqual(p1);
      }

      // after must match first non-empty index > expectedIdx
      let expectedAfter = -1;
      for (let i = expectedIdx + 1; i < lines.length; i++) {
        if (lines[i].text !== "") {
          expectedAfter = i;
          break;
        }
      }
      expect(Lrc.after(lines, expectedIdx)).toBe(expectedAfter);
    },
  ),
);

propTest(
  "oma-history classify monotonicity and exact boundary contract",
  property(
    gen.int({ min: 0, max: 70000 }),
    gen.int({ min: 0, max: 40000 }),
    gen.int({ min: 0, max: 40000 }),
    (durationMs, a, b, cx) => {
      const l1 = Math.min(a, b);
      const l2 = Math.max(a, b);
      const [r1, r2] = runHistoryPy<string[]>("classify_batch", {
        pairs: [
          [l1, durationMs],
          [l2, durationMs],
        ],
      });
      cx.collect(r1);
      const rank: Record<string, number> = {
        ignored: 0,
        skipped: 1,
        partial: 2,
        completed: 3,
      };
      expect(r1 in rank).toBe(true);
      expect(r2 in rank).toBe(true);
      // Listening longer never moves a play backward in classification rank
      expect(rank[r2]).toBeGreaterThanOrEqual(rank[r1]);

      const enough = durationMs > 0 ? Math.min(30000, Math.floor(durationMs * 0.5)) : 30000;
      if (l1 > 0 && l1 >= enough) expect(r1).toBe("completed");
      if (l2 < 2000 && !(l2 > 0 && l2 >= enough)) expect(r2).toBe("ignored");
    },
  ),
);

propTest(
  "oma-history norm_key collapses remasters & guests while keeping live/remix distinct",
  property(
    gen.constantFrom("Tomoko Aran", "Junko Yagami", "Tatsuro Yamashita", "Miki Matsubara"),
    gen.constantFrom("Slow Nights", "Bay City", "Ride On Time", "Stay With Me"),
    gen.constantFrom(
      " (2011 Remaster)",
      " - 2020 Digital Remastered",
      " [Remastered]",
      " (feat. Guest)",
      " ft. Guest",
    ),
    gen.constantFrom(" (Live)", " (Remix)"),
    (artist, title, sameSuffix, diffSuffix) => {
      const [base, withRemaster, withGuestArtist, withDiff] = runHistoryPy<string[]>(
        "norm_key_batch",
        {
          pairs: [
            [artist, title],
            [artist, `${title}${sameSuffix}`],
            [`${artist}, Someone Else`, title],
            [artist, `${title}${diffSuffix}`],
          ],
        },
      );
      expect(base.length).toBeGreaterThan(0);
      expect(withRemaster).toBe(base);
      expect(withGuestArtist).toBe(base);
      expect(withDiff).not.toBe(base);
    },
  ),
);
