#!/usr/bin/env bash
set -euo pipefail
source_root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
test_root=$(mktemp -d)
trap 'rm -rf -- "$test_root"' EXIT
cp "$source_root/"{AuthManager.qml,Api.js,OAuth.js} "$test_root/"
sed 's|import "../.." as Plugin|import "." as Plugin|' \
  "$source_root/tests/integration/AuthIdentity.qml" > "$test_root/shell.qml"
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen timeout 15s \
  qs --no-color -p "$test_root" > "$test_root/output" 2>&1 || {
  cat "$test_root/output"
  exit 1
}
rg -q AUTH_IDENTITY_PASS "$test_root/output" || {
  cat "$test_root/output"
  exit 1
}
echo 'Quickshell authorization integration passed.'

mkdir -p "$test_root/bin"
printf '#!/bin/sh\nexit 1\n' > "$test_root/bin/secret-tool"
chmod +x "$test_root/bin/secret-tool"
sed 's|import "../.." as Plugin|import "." as Plugin|' \
  "$source_root/tests/integration/AuthStartup.qml" > "$test_root/shell.qml"
env -u WAYLAND_DISPLAY PATH="$test_root/bin:$PATH" QT_QPA_PLATFORM=offscreen timeout 15s \
  qs --no-color -p "$test_root" > "$test_root/startup-output" 2>&1 || {
  cat "$test_root/startup-output"
  exit 1
}
rg -q AUTH_STARTUP_PASS "$test_root/startup-output" || {
  cat "$test_root/startup-output"
  exit 1
}
echo 'Quickshell startup identity integration passed.'

mkdir -p "$test_root/scripts"
cp "$source_root/NativeSession.qml" "$test_root/"
cp "$source_root/tests/fixtures/native-session.py" "$test_root/scripts/native-session.sh"
chmod +x "$test_root/scripts/native-session.sh"
cp "$source_root/tests/integration/NativeSession.qml" "$test_root/shell.qml"
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen timeout 10s \
  qs --no-color -p "$test_root" > "$test_root/native-output" 2>&1 || {
  cat "$test_root/native-output"
  exit 1
}
rg -q NATIVE_SESSION_PASS "$test_root/native-output" || {
  cat "$test_root/native-output"
  exit 1
}
echo 'Quickshell native login, cancellation and logout integration passed.'

cp "$source_root/SpotifyConnectManager.qml" "$test_root/"
printf '#!/usr/bin/env python3\nimport sys, time\nfor _ in range(3): sys.stdin.readline()\ntime.sleep(0.02)\n' > "$test_root/scripts/spotify-connect-device.py"
chmod +x "$test_root/scripts/spotify-connect-device.py"
cp "$source_root/tests/integration/ConnectControls.qml" "$test_root/shell.qml"
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen timeout 10s \
  qs --no-color -p "$test_root" > "$test_root/controls-output" 2>&1 || {
  cat "$test_root/controls-output"
  exit 1
}
rg -q CONNECT_CONTROLS_PASS "$test_root/controls-output" || {
  cat "$test_root/controls-output"
  exit 1
}
echo 'Quickshell asynchronous speaker control integration passed.'

mkdir -p "$test_root/app/plugin" "$test_root/state"
cp "$source_root/"*.qml "$source_root/"*.js "$test_root/app/plugin/"
cp -r "$source_root/skin" "$test_root/app/plugin/"
cp -r /usr/share/omarchy/shell/Commons /usr/share/omarchy/shell/Ui "$test_root/app/"
cp "$source_root/tests/integration/AppSmoke.qml" "$test_root/app/shell.qml"
if [[ -z ${WAYLAND_DISPLAY:-} ]]; then
  # Service/authentication tests still use real Quickshell without a compositor.
  sed -i '/Plugin.Panel {/d; /Plugin.BarWidget {/d; /panel.primaryNavigationItems()/,+1d' "$test_root/app/shell.qml"
  app_platform=offscreen
else
  app_platform=wayland
fi
env QT_QPA_PLATFORM="$app_platform" QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 XDG_STATE_HOME="$test_root/state" \
  OMARCHY_SPOTIFY_SKIN_DIR="$test_root/no-skin" \
  timeout 15s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/app-output" 2>&1 || {
  cat "$test_root/app-output"
  exit 1
}
rg -q APP_SMOKE_PASS "$test_root/app-output" || {
  cat "$test_root/app-output"
  exit 1
}
if rg -i 'ReferenceError|TypeError|binding loop|Cannot assign|Unable to assign|Failed to load configuration' "$test_root/app-output"; then
  exit 1
fi
echo 'Quickshell app smoke test passed.'

# Spotify is a playlist in memory here.
cp "$source_root/tests/fixtures/FakeSpotifyApi.qml" "$test_root/app/plugin/SpotifyApi.qml"
cp "$source_root/tests/integration/PlaylistReload.qml" "$test_root/app/shell.qml"
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen XDG_STATE_HOME="$test_root/reload-state" OMARCHY_SPOTIFY_SKIN_DIR="$test_root/no-skin" \
  timeout 20s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/reload-output" 2>&1 || {
  cat "$test_root/reload-output"
  exit 1
}
rg -q PLAYLIST_RELOAD_PASS "$test_root/reload-output" || {
  cat "$test_root/reload-output"
  exit 1
}
cp "$source_root/SpotifyApi.qml" "$test_root/app/plugin/"
echo 'Quickshell playlist reload test passed.'

# A made-up skin with a system font and no art, turned on and off while in use.
skin_home="$test_root/skin-home"
mkdir -p "$skin_home/skin" "$skin_home/.local/state/omarchy/current"
printf 'other\n' > "$skin_home/.local/state/omarchy/current/theme.name"
python3 - "$skin_home/skin/skin.json" "$(fc-match -f '%{file}' sans)" "$source_root/skin" <<'PYTHON'
import json, pathlib, re, shutil, sys
target, font, source = sys.argv[1:]
shutil.copy(font, pathlib.Path(target).with_name("font.ttf"))
keys = {key for path in pathlib.Path(source).glob("*.qml")
        for key in re.findall(r"Skin\.p\.(\w+)", path.read_text())}
palette = {key: "#336655" for key in keys} | {"fill": ["#336655"] * 3, "level": ["#336655"] * 3, "fx": {}}
pathlib.Path(target).write_text(json.dumps({"schema": 1, "name": "Test", "font": "Sans",
    "fonts": ["font.ttf", "font.ttf"], "fontSize": 16, "themes": {"test-light": "a", "test-dark": "b"},
    "palettes": {"a": palette, "b": palette}}))
PYTHON
cp "$source_root/tests/integration/SkinSwitch.qml" "$test_root/app/shell.qml"
env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/state" \
  OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
  timeout 15s qs --no-color -p "$test_root/app" > "$test_root/skin-output" 2>&1 || {
  cat "$test_root/skin-output"
  exit 1
}
rg -q SKIN_SWITCH_PASS "$test_root/skin-output" || {
  cat "$test_root/skin-output"
  exit 1
}
echo 'Quickshell skin switch test passed.'

# The same skin carrying its own look instead of following themes.
python3 - "$skin_home/skin/skin.json" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
path.write_text(json.dumps(pack | {"id": "own", "defaultMode": "a", "themes": {"*": "a"}}))
PYTHON
printf 'other\n' > "$skin_home/.local/state/omarchy/current/theme.name"
cp "$source_root/tests/integration/SkinOwnLook.qml" "$test_root/app/shell.qml"
for skin_step in first again early; do
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/own-state$([[ $skin_step == early ]] && echo -early)" SKIN_STEP="$skin_step" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/own-output" 2>&1 || {
    cat "$test_root/own-output"
    exit 1
  }
  rg -q SKIN_OWN_PASS "$test_root/own-output" || {
    cat "$test_root/own-output"
    exit 1
  }
done
echo 'Quickshell own-look skin test passed.'

# A skin names its own set of moves; one that names none keeps the default set.
cp "$source_root/tests/integration/SkinMoves.qml" "$test_root/app/shell.qml"
for move_set in "" winamp; do
  python3 - "$skin_home/skin/skin.json" "$move_set" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
pack.pop("moveset", None)
if sys.argv[2]:
    pack["moveset"] = {"profile": sys.argv[2], "sound": "off", "calmSwitch": True}
if sys.argv[2] == "winamp":
    pack["moveset"]["events"] = dict.fromkeys(["remove", "undo", "sort", "loading", "sleep", "theme"], "none")
for palette in pack["palettes"].values():
    palette["fx"] = {"cover": "#ffffff"}
path.write_text(json.dumps(pack))
PYTHON
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/moves-state-$move_set" MOVE_SET="$move_set" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/moves-output" 2>&1 || {
    cat "$test_root/moves-output"
    exit 1
  }
  rg -q SKIN_MOVES_PASS "$test_root/moves-output" || {
    cat "$test_root/moves-output"
    exit 1
  }
  if rg -i 'ReferenceError|TypeError' "$test_root/moves-output"; then
    exit 1
  fi
done
echo 'Quickshell skin moveset test passed.'

# Smooth art, rounded corners and text sizes are only for a skin that asks.
cp "$source_root/tests/integration/SkinSmooth.qml" "$test_root/app/shell.qml"
for smooth in no yes; do
  python3 - "$skin_home/skin/skin.json" "$smooth" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
pack |= {"smooth": sys.argv[2] == "yes", "artScale": 2, "radius": 8, "grip": 16, "nightMode": "a",
         "slices": {"key": 12}, "typeScale": {"caption": 12, "body": 14, "title": 17, "displayLarge": 26, "icon": 18}}
path.write_text(json.dumps(pack))
PYTHON
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/smooth-state-$smooth" SKIN_SMOOTH="$smooth" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/smooth-output" 2>&1 || {
    cat "$test_root/smooth-output"
    exit 1
  }
  rg -q SKIN_SMOOTH_PASS "$test_root/smooth-output" || {
    cat "$test_root/smooth-output"
    exit 1
  }
done
echo 'Quickshell smooth skin test passed.'

# Controls that spring under the pointer are only for a skin that asks.
cp "$source_root/tests/integration/SkinFeel.qml" "$test_root/app/shell.qml"
for feel in no yes mechanical; do
  python3 - "$skin_home/skin/skin.json" "$feel" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
pack["moveset"] = {"profile": "winamp"} | {"no": {}, "yes": {"feel": "spring-gloss"}, "mechanical": {"feel": "mechanical"}}[sys.argv[2]]
path.write_text(json.dumps(pack))
PYTHON
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/feel-state-$feel" SKIN_FEEL="$feel" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/feel-output" 2>&1 || {
    cat "$test_root/feel-output"
    exit 1
  }
  if ! rg -q SKIN_FEEL_PASS "$test_root/feel-output" \
      || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign' "$test_root/feel-output"; then
    cat "$test_root/feel-output"
    exit 1
  fi
done
echo 'Quickshell skin feel test passed.'

# Hi-fi sliders, a scroll handle and colors for one place are only for a skin that asks.
cp "$source_root/tests/integration/SkinDeck.qml" "$test_root/app/shell.qml"
for deck in no yes; do
  python3 - "$skin_home/skin/skin.json" "$deck" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
if sys.argv[2] == "yes":
    pack |= {"smooth": True, "gauge": "deck", "seekGrip": 30, "frames": {"list": {"art": "list", "groove": 12}},
             "levelRamp": True, "signs": {"chevron": "v"}, "slices": {"off": 5, "quiet": 5, "goLamp": 5},
             "bank": {"size": 26, "cap": 28, "play": 30, "toggle": 26, "gap": 1, "part": 5, "pad": 4}}
    for palette in pack["palettes"].values():
        palette |= {"titleInk": "#123456", "level": ["#00ff00", "#ff0000"]}
path.write_text(json.dumps(pack))
PYTHON
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/deck-state-$deck" SKIN_DECK="$deck" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/deck-output" 2>&1 || {
    cat "$test_root/deck-output"
    exit 1
  }
  if ! rg -q SKIN_DECK_PASS "$test_root/deck-output" \
      || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign' "$test_root/deck-output"; then
    cat "$test_root/deck-output"
    exit 1
  fi
done
# The tests below use the plain made-up skin again.
python3 - "$skin_home/skin/skin.json" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
for key in ("gauge", "seekGrip", "frames", "levelRamp", "signs", "slices", "bank"):
    pack.pop(key, None)
for palette in pack["palettes"].values():
    palette.pop("titleInk", None)
path.write_text(json.dumps(pack))
PYTHON
echo 'Quickshell hi-fi deck test passed.'

# Keys that are whole pictures, pixel for pixel, are only for a skin that asks.
cp "$source_root/tests/integration/SkinPixel.qml" "$test_root/app/shell.qml"
cp "$skin_home/skin/skin.json" "$skin_home/plain.json"
for pixel in no yes; do
  python3 - "$skin_home/skin" "$pixel" <<'PYTHON'
import base64, json, pathlib, sys
skin = pathlib.Path(sys.argv[1])
path = skin / "skin.json"
pack = json.loads(path.read_text())
keys = {"prev": [23, 18, 0], "play": [23, 18, 0], "next": [22, 18, 0], "shuffle": [47, 15, 1]}
(skin / "art").mkdir(exist_ok=True)
dot = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")
for key in keys:
    for state in ("", "-down", "-on", "-on-down"):
        (skin / "art" / f"a-t-{key}{state}.png").write_bytes(dot)
# The pictures alone change nothing.
pack |= {"smooth": True, "keys": keys}
if sys.argv[2] == "yes":
    pack |= {"pixel": 1.5, "gauge": "sprite", "grip": 14, "seekGrip": 29}
path.write_text(json.dumps(pack))
PYTHON
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/pixel-state-$pixel" SKIN_PIXEL="$pixel" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/pixel-output" 2>&1 || {
    cat "$test_root/pixel-output"
    exit 1
  }
  if ! rg -q SKIN_PIXEL_PASS "$test_root/pixel-output" \
      || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign' "$test_root/pixel-output"; then
    cat "$test_root/pixel-output"
    exit 1
  fi
done
mv "$skin_home/plain.json" "$skin_home/skin/skin.json"
rm -r "$skin_home/skin/art"
echo 'Quickshell key picture test passed.'

# Going from one skin to another, and to plain Omarchy, never mixes the two.
swap_home="$test_root/swap-home"
swap_skins="$swap_home/.local/share/omamp/skins"
mkdir -p "$swap_skins" "$swap_home/state/omamp" "$swap_home/.local/state/omarchy/current"
echo test-light > "$swap_home/.local/state/omarchy/current/theme.name"
for skin in one two; do cp -rL "$skin_home/skin" "$swap_skins/$skin"; done
python3 - "$swap_skins" <<'PYTHON'
import json, pathlib, sys
root = pathlib.Path(sys.argv[1])
for name in ("one", "two"):
    path = root / name / "skin.json"
    pack = json.loads(path.read_text()) | {"id": name, "name": name, "defaultMode": "a", "smooth": True}
    pack["frames"] = {"menu": {"art": "only-" + name, "slice": [2, 2, 2, 2], "shared": True}}
    path.write_text(json.dumps(pack))
PYTHON
echo '{"skin":"one"}' > "$swap_home/state/omamp/skin.json"
cp "$source_root/tests/integration/SkinSwap.qml" "$test_root/app/shell.qml"
env -u WAYLAND_DISPLAY -u OMARCHY_SPOTIFY_SKIN_DIR HOME="$swap_home" XDG_STATE_HOME="$swap_home/state" \
  QT_QPA_PLATFORM=offscreen timeout 15s qs --no-color -p "$test_root/app" > "$test_root/swap-output" 2>&1 || {
  cat "$test_root/swap-output"
  exit 1
}
if ! rg -q SKIN_SWAP_PASS "$test_root/swap-output" \
    || rg 'ReferenceError|TypeError|binding loop|Unable to assign|Cannot load font|SKIN_SWAP_FAIL' "$test_root/swap-output"; then
  cat "$test_root/swap-output"
  exit 1
fi
echo 'Quickshell skin swap test passed.'

# Classic Winamp skin files, taken in while the player runs. The archives are made up here.
wsz_home="$test_root/wsz-home"
wsz_skins="$wsz_home/.local/share/omamp/skins"
mkdir -p "$wsz_skins/omamp-classic" "$wsz_home/state" "$wsz_home/.local/state/omarchy/current"
echo test-light > "$wsz_home/.local/state/omarchy/current/theme.name"
if python3 -c 'import PIL' 2>/dev/null; then
  python3 "$source_root/tests/fixtures/make-wsz.py" "$test_root/wsz"
  mkdir -p "$test_root/app/plugin/scripts"
  cp "$source_root/scripts/import-wsz.py" "$test_root/app/plugin/scripts/"
  cp "$test_root/wsz/base.wsz" "$wsz_skins/omamp-classic/"
  text_font=$(fc-match -f '%{file}' 'sans:fontformat=TrueType')
  for weight in regular bold; do cp "$text_font" "$wsz_skins/omamp-classic/$weight.ttf"; done
  echo '{"id":"omamp-classic","version":8,"wszDeck":true,"moveset":{"profile":"winamp"}}' > "$wsz_skins/omamp-classic/skin.json"
  cp -rL "$swap_skins/one" "$wsz_skins/one"
  cp "$source_root/tests/integration/SkinWsz.qml" "$test_root/app/shell.qml"
  env -u WAYLAND_DISPLAY -u OMARCHY_SPOTIFY_SKIN_DIR -u OMAMP_SKIN_DIR OMAMP_BASE_WSZ="$wsz_skins/omamp-classic/base.wsz" HOME="$wsz_home" XDG_STATE_HOME="$wsz_home/state" WSZ_FILES="$test_root/wsz" \
    QT_QPA_PLATFORM=offscreen timeout 25s qs --no-color -p "$test_root/app" > "$test_root/wsz-output" 2>&1 || {
    cat "$test_root/wsz-output"
    exit 1
  }
  if ! rg -q SKIN_WSZ_PASS "$test_root/wsz-output" \
      || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|SKIN_WSZ_FAIL' "$test_root/wsz-output"; then
    cat "$test_root/wsz-output"
    exit 1
  fi
  # Kept: only what differs from the usual. Escaped or half-built: nothing.
  python3 - "$wsz_home" <<'PYTHON'
import json, pathlib, sys
home = pathlib.Path(sys.argv[1])
kept = json.loads((home / "state/omamp/skin.json").read_text())
assert kept["skin"] == "none" and kept["winampMode"] == "tiled" and kept["winampScale"] == "normal", kept
assert kept["winampPlaces"]["pl"] == [10, 475, 516, 400] and "winampShowArt" not in kept, kept
assert not list(home.rglob("*escaped*")) and not pathlib.Path("/tmp/omarchy-spotify-escaped.bmp").exists()
skins = home / ".local/share/omamp/skins"
assert not list(skins.glob(".*")), list(skins.iterdir())
for name in ("omamp-classic", "wsz-red-1-20", "wsz-slip"):
    assert (skins / name / "art/a-w-shade.png").exists() and (skins / name / "preview.png").exists(), name
from PIL import Image
sizes = {"bg": (275, 116), "title": (275, 14), "sliders": (209, 129), "thumb": (11, 11), "thumb-down": (11, 11), "presets": (44, 12), "presets-down": (44, 12),
    "graph-bg": (113, 19), "graph-col": (1, 19), "preamp-line": (113, 1), "close-down": (9, 9), "shade": (275, 14)}
sizes.update({f"{key}{state}": (wide, 12) for key, wide in (("on", 26), ("auto", 32)) for state in ("", "-down", "-on", "-on-down")})
for name in ("omamp-classic", "wsz-red-1-20", "wsz-slip"):
    assert (skins / name / "source.wsz").read_bytes()[:2] == b"PK", name
    assert len(json.loads((skins / name / "skin.json").read_text())["palettes"]["a"]["vis"]) == 24, name
for name in ("omamp-classic", "wsz-red-1-20", "wsz-slip"):
    pack = json.loads((skins / name / "skin.json").read_text())
    assert pack["eq"] is True and len(pack["palettes"]["a"]["eqLine"]) == 19, name
    for part, size in sizes.items():
        assert Image.open(skins / name / f"art/a-eq-{part}.png").size == size, (name, part)
# A skin made by an older version is cut again from the archive it kept, under its own name.
import subprocess
old = skins / "wsz-slip/skin.json"
pack = json.loads(old.read_text())
pack.update(version=9, name="Kept name")
old.write_text(json.dumps(pack))
(skins / "wsz-slip/art/a-bogus.png").touch()
script = home.parent / "app/plugin/scripts/import-wsz.py"
said = json.loads(subprocess.run([sys.executable, "-I", script, "--root", skins, "--refresh"], env={"HOME": str(home), "PATH": "/usr/bin", "OMAMP_BASE_WSZ": str(skins / "omamp-classic/base.wsz")}, capture_output=True, text=True, check=True).stdout.splitlines()[-1])
assert said["refreshed"] == ["wsz-slip"] and not said["failed"], said
again = json.loads(old.read_text())
assert again["version"] > 9 and again["name"] == "Kept name" and again["source"]["file"] == pack["source"]["file"], again
assert not (skins / "wsz-slip/art/a-bogus.png").exists() and (skins / "wsz-slip/source.wsz").exists()
red = Image.open(skins / "wsz-red-1-20/art/a-eq-shade.png").getpixel((0, 0))
assert red[:3] == (128, 32, 32), "a skin without eq_ex.bmp rolls up in its own colors"
PYTHON
  echo 'Quickshell .wsz import test passed.'

  # Mouse pointers: every kind of 1999 comes out with its hole, damaged ones are only left out.
  HOME="$wsz_home" OMAMP_BASE_WSZ="$wsz_skins/omamp-classic/base.wsz" python3 -I "$source_root/scripts/import-wsz.py" "$test_root/wsz/hands.wsz" --root "$wsz_skins" > "$test_root/hands-output"
  python3 - "$wsz_skins" <<'PYTHON'
import json, pathlib, sys
from PIL import Image
skins = pathlib.Path(sys.argv[1])
got = json.loads((skins / "wsz-hands/skin.json").read_text())["cursors"]
assert sorted(got) == ["eqslid", "normal", "posbar", "psize", "songname", "titlebar", "volbal"], got
for name in ("normal", "titlebar", "posbar", "volbal", "eqslid"):
    assert got[name] == [3, 5, 32, 32], (name, got[name])
    picture = Image.open(skins / f"wsz-hands/art/c-{name}.png")
    assert picture.mode == "RGBA" and picture.size == (32, 32), name
    seen = {(x, y) for x in range(32) for y in range(32) if picture.getpixel((x, y))[3]}
    assert seen == {(x, y) for x in range(4, 20) for y in range(6, 24)} - {(x, y) for x in (10, 11) for y in (10, 11)}, name
    assert {picture.getpixel(p) for p in seen} == {(255, 0, 0, 255)}, name
assert got["songname"] == [7, 8, 32, 32]
assert got["psize"] == [3, 5, 32, 32, [[0, 100], [1, 200]]] and Image.open(skins / "wsz-hands/art/c-psize.png").size == (64, 32), got["psize"]
assert json.loads((skins / "wsz-slip/skin.json").read_text())["cursors"] == {}, "nothing is borrowed"
PYTHON
  echo 'Winamp mouse pointer import test passed.'

  if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
    cp "$source_root/tests/integration/WinampModes.qml" "$test_root/app/shell.qml"
    echo '{"skin":"omamp-classic"}' > "$wsz_home/state/omamp/skin.json"
    env -u OMARCHY_SPOTIFY_SKIN_DIR -u OMAMP_SKIN_DIR HOME="$wsz_home" XDG_STATE_HOME="$wsz_home/state" \
      QT_QPA_PLATFORM=wayland QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 \
      timeout 30s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/modes-output" 2>&1 || {
      cat "$test_root/modes-output"
      exit 1
    }
    if ! rg -q WINAMP_MODES_PASS "$test_root/modes-output" \
        || rg -i 'ReferenceError|TypeError|binding loop|winamp.*Unable to assign|WINAMP_MODES_FAIL' "$test_root/modes-output"; then
      cat "$test_root/modes-output"
      exit 1
    fi
    echo 'Quickshell Winamp windows test passed.'

    # The equalizer window, and the repeat key while a local player that cannot repeat plays.
    cp "$source_root/tests/integration/WinampCursor.qml" "$test_root/app/shell.qml"
    echo '{"skin":"wsz-hands"}' > "$wsz_home/state/omamp/skin.json"
    env -u OMARCHY_SPOTIFY_SKIN_DIR -u OMAMP_SKIN_DIR HOME="$wsz_home" XDG_STATE_HOME="$wsz_home/state" \
      QT_QPA_PLATFORM=wayland QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 \
      timeout 20s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/cursor-output" 2>&1 || {
      cat "$test_root/cursor-output"
      exit 1
    }
    if ! rg -q WINAMP_CURSOR_PASS "$test_root/cursor-output" \
        || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|Cannot open.*c-|WINAMP_CURSOR_FAIL' "$test_root/cursor-output"; then
      cat "$test_root/cursor-output"
      exit 1
    fi
    rg -q '"winampCustomCursors": *false' "$wsz_home/state/omamp/skin.json"
    echo 'Quickshell Winamp mouse pointer test passed.'

    cp "$source_root/tests/integration/WinampEq.qml" "$test_root/app/shell.qml"
    echo '{"skin":"omamp-classic","winampPlaces":{"unit":1,"main":[100,40],"art":[100,156],"pl":[100,272,275,300]}}' > "$wsz_home/state/omamp/skin.json"
    env -u OMARCHY_SPOTIFY_SKIN_DIR -u OMAMP_SKIN_DIR HOME="$wsz_home" XDG_STATE_HOME="$wsz_home/state" \
      QT_QPA_PLATFORM=wayland QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 \
      timeout 30s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/eq-output" 2>&1 || {
      cat "$test_root/eq-output"
      exit 1
    }
    if ! rg -q WINAMP_EQ_PASS "$test_root/eq-output" \
        || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|Cannot open.*eq-|WINAMP_EQ_FAIL' "$test_root/eq-output"; then
      cat "$test_root/eq-output"
      exit 1
    fi
    python3 - "$wsz_home/state/omamp/skin.json" <<'PYTHON'
import json, pathlib, sys
kept = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert kept["winampShowEq"] is True and kept["winampEqPreset"] == "Custom" and len(kept["winampEqBands"]) == 10, kept
assert "winampEqOn" not in kept and "eq" in kept["winampPlaces"], kept
PYTHON
    echo 'Quickshell Winamp equalizer test passed.'

    # Opening the player: the first frame that shows it is the last one.
    cp "$source_root/tests/integration/WinampOpen.qml" "$test_root/app/shell.qml"
    echo '{"skin":"omamp-classic","winampShowStage":true,"winampShowEq":true}' > "$wsz_home/state/omamp/skin.json"
    env -u OMARCHY_SPOTIFY_SKIN_DIR -u OMAMP_SKIN_DIR HOME="$wsz_home" XDG_STATE_HOME="$wsz_home/state" \
      QT_QPA_PLATFORM=wayland QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 \
      timeout 30s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/open-output" 2>&1 || {
      cat "$test_root/open-output"
      exit 1
    }
    if ! rg -q WINAMP_OPEN_PASS "$test_root/open-output" \
        || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|WINAMP_OPEN_FAIL' "$test_root/open-output"; then
      cat "$test_root/open-output"
      exit 1
    fi
    rg -o 'OPENED.*' "$test_root/open-output"
    echo 'Quickshell Winamp opening test passed.'

    # Lyrics and visualizers, with a helper and a sound server made up here.
    cp "$source_root/scripts/winamp-fft.py" "$test_root/app/plugin/scripts/"
    lyrics_home="$wsz_home/.config/omarchy/plugins/stappmus.lyrics"
    mkdir -p "$lyrics_home" "$test_root/sound"
    cat > "$lyrics_home/omasing-lyrics" <<'PYTHON'
#!/usr/bin/env python3
import json, sys
song = json.loads(sys.argv[2])["title"]
print(json.dumps({"state": "not-found"} if song == "None" else {"state": "ready", "plainLyrics": "one\ntwo",
    "syncedLyrics": "" if song == "Plain" else "[00:10.00]one\n[00:25.00]two\n[00:30.50]three"}))
PYTHON
    cat > "$test_root/sound/parec" <<'PYTHON'
#!/usr/bin/env python3
import math, struct, sys, time
at = 0
while True:
    sys.stdout.buffer.write(struct.pack("<735h", *(int(9000 * math.sin((at + i) * .06) + 5000 * math.sin((at + i) * .5)) for i in range(735))))
    sys.stdout.buffer.flush()
    at += 735
    time.sleep(1 / 30)
PYTHON
    chmod +x "$lyrics_home/omasing-lyrics" "$test_root/sound/parec"
    mkdir -p "$test_root/pictures"
    cp "$source_root/tests/integration/WinampStage.qml" "$test_root/app/shell.qml"
    echo '{"skin":"omamp-classic"}' > "$wsz_home/state/omamp/skin.json"
    env -u OMARCHY_SPOTIFY_SKIN_DIR -u OMAMP_SKIN_DIR WINAMP_STAGE_PICTURES="$test_root/pictures" PATH="$test_root/sound:$PATH" HOME="$wsz_home" XDG_STATE_HOME="$wsz_home/state" \
      QT_QPA_PLATFORM=wayland QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 \
      timeout 30s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/stage-output" 2>&1 || {
      cat "$test_root/stage-output"
      exit 1
    }
    if ! rg -q WINAMP_STAGE_PASS "$test_root/stage-output" \
        || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|WINAMP_STAGE_FAIL' "$test_root/stage-output"; then
      cat "$test_root/stage-output"
      exit 1
    fi
    sleep 0.5
    if pgrep -f "$test_root/(sound/parec|app/plugin/scripts/winamp-fft)"; then
      echo 'The listener outlived the player.'
      exit 1
    fi
    # Every picture is there, all over, in many shades and with dark between them.
    python3 - "$test_root/pictures" <<'PYTHON'
import pathlib, sys
from PIL import Image
def pixels(image):
    data = image.tobytes()
    return [tuple(data[i:i + 3]) for i in range(0, len(data), 3)]
found = sorted(pathlib.Path(sys.argv[1]).glob("*.png"))
assert len(found) == 18, [one.name for one in found]
for one in found:
    picture = Image.open(one).convert("RGB")
    small = picture.resize((64, 36), Image.BOX)
    light = [max(p) for p in pixels(small)]
    lit = sum(v > 14 for v in light) / len(light)
    shades = len({tuple(c >> 3 for c in p) for p in pixels(picture)})
    halves = [sum(v > 14 for i, v in enumerate(light) if (i % 64 < 32) == left) for left in (True, False)]
    assert lit > 0.12 and shades > 40 and max(light) > 60 and min(halves) > 40, (one.name, lit, shades, max(light), halves)
PYTHON
    python3 - "$source_root/scripts/winamp-fft.py" <<'PYTHON'
import json, math, struct, subprocess, sys
def bands(hertz):
    sound = b"".join(struct.pack("<h", int(12000 * math.sin(2 * math.pi * hertz * i / 22050))) for i in range(22050))
    done = subprocess.run([sys.executable, "-I", sys.argv[1], "--stdin"], input=sound, capture_output=True, check=True)
    frames = [json.loads(line) for line in done.stdout.splitlines()]
    assert 27 <= len(frames) <= 30, len(frames)
    for one in frames:
        assert [len(one[key]) for key in "bmw"] == [32, 19, 48] and all(0 <= v <= 1 for v in one["b"] + one["m"]) and all(-1 <= v <= 1 for v in one["w"])
    return frames[-1]["b"]
for hertz, band in ((60, 2), (1000, 18), (9000, 31)):
    found = bands(hertz)
    assert abs(found.index(max(found)) - band) <= 1, (hertz, found)
assert max(bands(0)) == 0

import random
rate, dice = 22050, random.Random(5)
def kick(d): return 0.7 * math.sin(2 * math.pi * (55 * d + 1.6 * (1 - math.exp(-d * 30)))) * math.exp(-d * 9) if 0 <= d < 0.5 else 0
def snare(d): return 0.5 * (dice.uniform(-1, 1) * math.exp(-d * 18) + 0.4 * math.sin(2 * math.pi * 190 * d) * math.exp(-d * 20)) if 0 <= d < 0.4 else 0
def hits(sound, seconds=5):
    data = struct.pack(f"<{rate * seconds}h", *(int(32000 * max(-1, min(1, sound(i / rate)))) for i in range(rate * seconds)))
    done = subprocess.run([sys.executable, "-I", sys.argv[1], "--stdin"], input=data, capture_output=True, check=True)
    frames = [json.loads(line) for line in done.stdout.splitlines()]
    assert all(0 <= one[key] <= 1 for one in frames for key in ("kick", "snare", "flux"))
    return [[i / 30 for i, one in enumerate(frames) if one[key] > 0.3] for key in ("kick", "snare")] + [max(one["flux"] for one in frames)]
def chord(t): return 0.12 * math.sin(2 * math.pi * 220 * t) + 0.08 * math.sin(2 * math.pi * 330 * t) + 0.12 * math.sin(2 * math.pi * 65 * t)
# A kick on every whole second and a snare on every half, bare, over held notes, and very soft.
for name, sound in {"bare": lambda t: kick(t % 1) + snare((t - 0.5) % 1 if t >= 0.5 else -1),
                    "over a chord": lambda t: 0.8 * (kick(t % 1) + snare((t - 0.5) % 1 if t >= 0.5 else -1)) + chord(t),
                    "soft": lambda t: 0.04 * (kick(t % 1) + snare((t - 0.5) % 1 if t >= 0.5 else -1) + chord(t))}.items():
    low, high, _ = hits(sound)
    assert len(low) == 4 and all(abs(t - (i + 1)) < 0.07 for i, t in enumerate(low)), (name, "kicks", low)
    assert len(high) == 5 and all(abs(t - (i + 0.5)) < 0.07 for i, t in enumerate(high)), (name, "snares", high)
for name, sound in {"silence": lambda t: 0, "a low hum": lambda t: 0.5 * math.sin(2 * math.pi * 55 * t), "a low note": lambda t: 0.5 * math.sin(2 * math.pi * 100 * t),
                    "a high note": lambda t: 0.5 * math.sin(2 * math.pi * 3000 * t), "a chord": chord}.items():
    low, high, flux = hits(sound)
    assert not low and not high and flux < 0.05, (name, low, high, flux)
PYTHON
    echo 'Quickshell Winamp lyrics and visualizer test passed.'
  else
    echo 'Quickshell Winamp windows test skipped: no compositor.'
  fi
else
  echo 'Quickshell .wsz import test skipped: Pillow is not installed.'
fi

# The play history, its command, and what the command may ask of the player.
PYTHONDONTWRITEBYTECODE=1 python3 "$source_root/tests/test_history.py"
mkdir -p "$test_root/history/plugin/scripts"
cp "$source_root/"*.js "$test_root/history/plugin/"
cp -r "$source_root/skin" "$test_root/history/plugin/"
cp "$source_root/scripts/oma-history.py" "$test_root/history/plugin/scripts/"
cp -r /usr/share/omarchy/shell/Commons /usr/share/omarchy/shell/Ui "$test_root/history/"
cp "$source_root/tests/fixtures/QuietService.qml" "$test_root/history/"
cp "$source_root/tests/integration/WinampHistory.qml" "$test_root/history/shell.qml"
env -u WAYLAND_DISPLAY -u OMAMP_DB HOME="$test_root/history-home" XDG_STATE_HOME="$test_root/history-state" QT_QPA_PLATFORM=offscreen \
  timeout 30s qs --no-color -p "$test_root/history" > "$test_root/history-output" 2>&1 || {
  cat "$test_root/history-output"
  exit 1
}
if ! rg -q WINAMP_HISTORY_PASS "$test_root/history-output" \
    || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|WINAMP_HISTORY_FAIL' "$test_root/history-output"; then
  cat "$test_root/history-output"
  exit 1
fi
python3 - "$test_root/history-state/omamp/history.db" <<'PYTHON'
import sqlite3, sys, time
for _ in range(50):
    base = sqlite3.connect(sys.argv[1])
    found = dict(base.execute("SELECT track_id, play_count FROM tracks"))
    base.close()
    if "last" in found:
        break
    time.sleep(0.1)
assert found == {"one": 1, "three": 1, "last": 1}, found
PYTHON
echo 'Quickshell play history and omamp test passed.'

# Files, YouTube and Spotify in one queue. mpv plays into nothing; YouTube is made up here.
PYTHONDONTWRITEBYTECODE=1 python3 "$source_root/tests/test_library.py"
if command -v mpv >/dev/null 2>&1 && command -v ffmpeg >/dev/null 2>&1; then
  PYTHONDONTWRITEBYTECODE=1 python3 "$source_root/tests/test_mpv.py"
  cp "$source_root/scripts/"omamp-*.py "$test_root/history/plugin/scripts/"
  cp "$source_root/tests/integration/WinampSources.qml" "$test_root/history/shell.qml"
  python3 "$source_root/tests/fixtures/make-music.py" "$test_root/music"
  python3 "$source_root/tests/fixtures/fake-youtube.py" "$test_root/tube" > "$test_root/tube-output" &
  tube=$!
  for _ in {1..100}; do [[ -s $test_root/tube-output ]] && break; sleep 0.1; done
  sources=0
  env HOME="$test_root/sources-home" XDG_STATE_HOME="$test_root/sources-state" XDG_CACHE_HOME="$test_root/sources-cache" XDG_CONFIG_HOME="$test_root/sources-config" \
    MUSIC="$test_root/music" PATH="$test_root/tube/bin:$PATH" OMAMP_MPV_AO=null OMAMP_MPV_CA="$test_root/tube/cert.pem" QT_QPA_PLATFORM=offscreen \
    timeout 150s qs --no-color -p "$test_root/history" > "$test_root/sources-output" 2>&1 || sources=$?
  kill "$tube" 2>/dev/null || true
  wait "$tube" 2>/dev/null || true
  # What a singleton says while it is taken down at the end does not count.
  sed -i '/WINAMP_SOURCES_PASS/q' "$test_root/sources-output"
  if ((sources)) || ! rg -q WINAMP_SOURCES_PASS "$test_root/sources-output" \
      || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign|WINAMP_SOURCES_FAIL' "$test_root/sources-output"; then
    cat "$test_root/sources-output"
    exit 1
  fi
  echo 'Quickshell files, YouTube and mixed queue test passed.'
else
  echo 'Quickshell files, YouTube and mixed queue test skipped: mpv or ffmpeg is not installed.'
fi

# Covers on discs are only for a smooth skin that asks.
cp "$source_root/tests/integration/SkinDisc.qml" "$test_root/app/shell.qml"
for disc in square pixels disc; do
  python3 - "$skin_home/skin/skin.json" "$disc" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
pack.pop("artShape", None)
pack["smooth"] = sys.argv[2] != "pixels"
if sys.argv[2] != "square":
    pack["artShape"] = "disc"
path.write_text(json.dumps(pack))
PYTHON
  env -u WAYLAND_DISPLAY HOME="$skin_home" XDG_STATE_HOME="$skin_home/disc-state-$disc" SKIN_DISC="$disc" \
    OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" QT_QPA_PLATFORM=offscreen \
    timeout 15s qs --no-color -p "$test_root/app" > "$test_root/disc-output" 2>&1 || {
    cat "$test_root/disc-output"
    exit 1
  }
  if ! rg -q SKIN_DISC_PASS "$test_root/disc-output" \
      || rg -i 'ReferenceError|TypeError|binding loop|Unable to assign' "$test_root/disc-output"; then
    cat "$test_root/disc-output"
    exit 1
  fi
done
echo 'Quickshell disc cover test passed.'

# The brand plate needs the real window, so this one needs a compositor.
if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
  cp "$source_root/tests/integration/SkinBrand.qml" "$test_root/app/shell.qml"
  # The stand-in font is wider than a skin's own; a skin names a size that fits.
  python3 - "$skin_home/skin/skin.json" <<'PYTHON'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
pack = json.loads(path.read_text())
pack["typeScale"]["brand"] = 11
path.write_text(json.dumps(pack))
PYTHON
  env HOME="$skin_home" XDG_STATE_HOME="$skin_home/brand-state" OMARCHY_SPOTIFY_SKIN_DIR="$skin_home/skin" \
    QT_QPA_PLATFORM=wayland QT_QPA_PLATFORMTHEME=generic NO_AT_BRIDGE=1 \
    timeout 20s dbus-run-session -- qs --no-color -p "$test_root/app" > "$test_root/brand-output" 2>&1 || {
    cat "$test_root/brand-output"
    exit 1
  }
  if ! rg -q SKIN_BRAND_PASS "$test_root/brand-output" || rg -i 'binding loop' "$test_root/brand-output"; then
    cat "$test_root/brand-output"
    exit 1
  fi
  echo 'Quickshell brand plate test passed.'
else
  echo 'Quickshell brand plate test skipped: no compositor.'
fi
