#!/usr/bin/env python3
"""Persistent JSON-lines worker wrapping the REAL scripts/oma-history.py for tear model tests."""
import contextlib, importlib.util, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = importlib.util.spec_from_file_location("oma_history", os.path.abspath(os.path.join(HERE, "../../scripts/oma-history.py")))
mod = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(mod)


def main():
    db_path = sys.argv[1]
    for raw in sys.stdin:
        raw = raw.strip()
        if not raw:
            continue
        try:
            req = json.loads(raw)
            op = req["op"]
            with contextlib.closing(mod.connect(db_path)) as base:
                if op == "record":
                    out = mod.record(base, req["event"])
                elif op == "rate":
                    out = mod.rate(base, req["song"], req.get("rating"), req.get("note"))
                elif op == "unheard":
                    out = mod.unheard(base, req["songs"], req.get("also", []))
                elif op == "stats":
                    out = mod.stats(base, top=20, recent=20, skips=20, start=0, artist="")
                elif op == "shelf":
                    out = mod.shelf(base, limit=50)
                elif op == "inspect":
                    tracks = [dict(r) for r in base.execute("SELECT * FROM tracks ORDER BY track_id")]
                    plays = [dict(r) for r in base.execute("SELECT * FROM plays ORDER BY id")]
                    out = {"tracks": tracks, "plays": plays}
                else:
                    raise ValueError(f"unknown op: {op}")
            sys.stdout.write(json.dumps({"ok": True, "out": out}, ensure_ascii=False) + "\n")
            sys.stdout.flush()
        except Exception as exc:
            sys.stdout.write(json.dumps({"ok": False, "error": f"{type(exc).__name__}: {exc}"}, ensure_ascii=False) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    main()
