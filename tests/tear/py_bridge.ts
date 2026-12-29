import { spawnSync } from "node:child_process";
import { resolve } from "node:path";

const SCRIPTS_DIR = resolve(import.meta.dir, "../../scripts");

/**
 * Runs a small JSON-RPC batch against the real `scripts/oma-history.py`
 * module using Python 3. Used by property tests and model hosts.
 */
export function runHistoryPy<T = unknown>(
  op: string,
  payload: Record<string, unknown>,
  dbPath?: string,
): T {
  const code = `
import importlib.util, json, sys, contextlib
spec = importlib.util.spec_from_file_location("oma_history", ${JSON.stringify(resolve(SCRIPTS_DIR, "oma-history.py"))})
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
req = json.loads(sys.stdin.read())
op = req["op"]
p = req["payload"]
db = req.get("db")
if op == "classify_batch":
    out = [mod.classify(a, b) for a, b in p["pairs"]]
elif op == "norm_key_batch":
    out = [mod.norm_key(a, b) for a, b in p["pairs"]]
elif op == "track_id_batch":
    out = [mod.track_id(v) for v in p["values"]]
elif op == "db_op":
    with contextlib.closing(mod.connect(db)) as base:
        kind = p["kind"]
        if kind == "record":
            out = mod.record(base, p["event"])
        elif kind == "rate":
            out = mod.rate(base, p["song"], p.get("rating"), p.get("note"))
        elif kind == "unheard":
            out = mod.unheard(base, p["songs"], p.get("also", []))
        elif kind == "stats":
            out = mod.stats(base, top=p.get("top", 20), recent=p.get("recent", 20), skips=p.get("skips", 20), start=p.get("start", 0), artist=p.get("artist", ""))
        elif kind == "smart":
            out = mod.smart(base, p["name"], limit=p.get("limit", 50), now=p.get("now"))
        elif kind == "shelf":
            out = mod.shelf(base, limit=p.get("limit", 50))
        elif kind == "inspect":
            tracks = [dict(r) for r in base.execute("SELECT * FROM tracks ORDER BY track_id")]
            plays = [dict(r) for r in base.execute("SELECT * FROM plays ORDER BY id")]
            out = {"tracks": tracks, "plays": plays}
        else:
            raise ValueError(f"unknown db_op kind: {kind}")
else:
    raise ValueError(f"unknown op: {op}")
print(json.dumps({"ok": True, "out": out}, ensure_ascii=False))
`;
  const proc = spawnSync("python3", ["-c", code], {
    input: JSON.stringify({ op, payload, db: dbPath }),
    encoding: "utf8",
    timeout: 15000,
  });
  if (proc.status !== 0) {
    throw new Error(`oma-history.py failed (exit ${proc.status}): ${proc.stderr || proc.stdout}`);
  }
  const parsed = JSON.parse(proc.stdout) as { ok: boolean; out: T };
  return parsed.out;
}
