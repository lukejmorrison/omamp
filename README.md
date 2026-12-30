# omAmp

**Classic Winamp 2.x skinnable Spotify player for Omarchy — with drag-and-drop `.wsz` skins, 60fps audio visualizers, synced karaoke lyrics, local play stats, and an AI DJ CLI.**

Built on [Omarchy Spotify](https://github.com/stappmus/Omarchy-Spotify) (Quickshell + native Rust Spotify backend, ~60 MB RAM instead of Electron).

![omAmp preview](preview.png)

## Features

- **Real `.wsz` Winamp 2.x skin engine:** Ships with an original MIT-licensed **omAmp Classic** skin out of the box. Drag and drop any classic `.wsz` skin onto any window (or click **SET → IMPORT .WSZ…**) to reskin the entire player live — including pixel-sharp `MAIN`, `PLEDIT`, `EQMAIN` sliders, `VISCOLOR`, bitmap key fonts, and custom `.cur` / animated `.ani` cursors.
- **Modular magnetic windows + tiled rack:** Floating by default with magnetic snap-docking (MAIN, ART, PL, EQ, and VIS/LYRICS) and windowshade roll-up. Hit `Super+T` (or toggle in `SET`) to switch into a single tiled rack, or pop open the compact mini player from your Omarchy bar.
- **60fps GPU-shader visualizers + karaoke lyrics:** 6 audio-reactive visualizers (`MILKDROP`, `HORIZON`, `SPECTRUM`, `3D WIRE`, `SCOPE`, `RAIN`) driven by a lightweight PipeWire FFT listener with kick/snare onset detection, plus full-screen synced lyrics and lower-third karaoke mode when paired with **Omasing**.
- **Local music and YouTube, no login needed:** Drop files, folders or `.m3u8` lists on the player, or paste a YouTube song or playlist link. They play through a headless `mpv`, and the 10-band equalizer really changes their sound (with Spotify it only moves). Needs `mpv`, `ffmpeg` and, for YouTube, `yt-dlp`.
- **One queue, mixed playlists:** Songs from your disk, YouTube and Spotify follow each other in one queue and can be saved together as one playlist. Export any of them as `.m3u8`.
- **Local play history & ratings:** Every play, skip, star rating, and note is saved locally in SQLite (`~/.local/state/omamp/history.db`), powering smart views (`Top Played`, `Recently Played`, `Top Rated`, `Forgotten Favorites`) right inside `LIB`.
- **Agent-native `omamp` CLI + skill:** Control playback, query your listening stats, find unheard tracks, build playlists, or ask your coding agent to **DJ live** (*"DJ for me, let's play some Bossa Nova"*) using the bundled [agent skill](skills/omamp/SKILL.md).

## Getting Skins (Winamp Skin Museum)

Browse **90,000+ classic `.wsz` skins** on the **[Winamp Skin Museum (`skins.webamp.org`)](https://skins.webamp.org)**:

1. Find any classic Winamp 2.x skin on **[skins.webamp.org](https://skins.webamp.org)** and download its `.wsz` file.
2. Drag and drop the `.wsz` file straight onto any omAmp window (or open **SET → IMPORT .WSZ…**).
3. omAmp slices the sprites, converts its pixel key font, imports its custom `.cur`/`.ani` cursors, and applies the skin in under a second.

*(Only classic Winamp 2.x `.wsz` skins are supported; Winamp 3 `.wal` modern skins are refused cleanly.)*

## Install

Requires **Omarchy 4**, a **Spotify Premium** account, and `python-pillow` (for `.wsz` skin importing):

```bash
omarchy plugin add https://github.com/itskaitou/omamp.git --enable
```

Run the setup script once to install the playback backend, symlink the `omamp` CLI (`~/.local/bin/omamp`), and link the agent skill (`~/.agents/skills/omamp`):

```bash
~/.config/omarchy/plugins/itskaitou.omamp/scripts/setup.sh
```

Then open omAmp from your Omarchy bar and sign in to Spotify.

### Optional: Synced Lyrics & Karaoke

Install **[Omasing](https://github.com/stappmus/Omasing)** (`stappmus.lyrics`) so omAmp can fetch time-synced lyrics for **LYRICS** and **KARAOKE** mode inside the Stage window. Without it, visualizers work normally and lyrics buttons stay cleanly disabled.

## Agent CLI & AI DJ (`omamp`)

`omamp` talks to the running player over Quickshell IPC (`itskaitou.omamp.music`) and reads your local SQLite history — **no Spotify tokens or keyring access are ever exposed to the CLI or agent**.

```bash
omamp status --json                         # current track, position, play count, rating
omamp vibe --limit 15 --json                # one-shot DJ snapshot: status + queue + recent + stats
omamp queue --json                          # inspect Up Next
omamp queue spotify:track:ID1 ID2 --json    # cut straight into Up Next in exact order
omamp search "q1" "q2" "q3" --limit 3 --json | \
  omamp unheard --tracks-json - --include-saved --json
omamp stats --top 25 --since 30d --json     # local listening stats
omamp track now --rate 5 --note "great bass"
```

With the bundled [skills/omamp/SKILL.md](skills/omamp/SKILL.md) linked into `~/.agents/skills/omamp` (and `~/.claude/skills/omamp`), you can ask your agent directly:
- *"DJ for me, let's play some Bossa Nova."*
- *"DJ some tracks you think I'd like that I haven't played yet."*
- *"Cook me up a playlist of City Pop I haven't heard."*
- *"What have I played most this month?"*

## Regenerating the Default Skin

The bundled `assets/omamp-classic.wsz` is an original MIT-licensed Winamp 2.x skin generated procedurally from scratch:

```bash
python3 scripts/build-default-skin.py
```

## Testing

```bash
scripts/test.sh
python3 tests/test_history.py -v
scripts/test-quickshell.sh
```

## Remove it completely

```bash
~/.config/omarchy/plugins/itskaitou.omamp/scripts/uninstall.sh
```

This disables and removes the `itskaitou.omamp` plugin, stops and purges its playback backend unit, removes the `omamp` CLI and skill symlinks, and restarts the Omarchy shell. Your local play history (`~/.local/state/omamp/history.db`) and imported skins (`~/.local/share/omamp/skins`) can be deleted manually if you don't want to keep them.

## Credits & License

- Built on **[Omarchy Spotify](https://github.com/stappmus/Omarchy-Spotify)** by **stappmus** (and pairs with **[Omasing](https://github.com/stappmus/Omasing)** for synced lyrics).
- `.wsz` skin compatibility inspired by **[Webamp](https://webamp.org)** and the **[Winamp Skin Museum](https://skins.webamp.org)** by Jordan Eldredge.
- Native Spotify backend adapters include code from [spotatui](https://github.com/LargeModGames/spotatui) (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
- Licensed under the **MIT License** (see [LICENSE](LICENSE)).
