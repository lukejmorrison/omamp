---
name: omamp
description: Control omAmp (Spotify, music files on this computer and YouTube in one queue, on Omarchy), DJ live by queueing tracks to match the user's vibe, and query local play history through the `omamp` CLI. Use when asked what is playing, to play a file, a folder or a YouTube link, to import a YouTube playlist, to make a playlist with songs from different places, to DJ ("DJ for me", "queue up some tracks", "keep this vibe going", "pick what plays next"), to play, pause, skip, seek, queue, shuffle, or change volume, to check most played / recent / skipped tracks, to rate or note a song, to find unheard tracks, or to build a Spotify playlist.
---

# omamp

`omamp` talks to the running **omAmp** plugin in the Omarchy shell and reads the local SQLite play history and music library on this computer. Files and YouTube need no Spotify login. Add `--json` to any command for structured output; plain text is for people. Failures exit with `1` and, with `--json`, print `{"ok": false, "error": "…"}`.

## Rules

- **Only through `omamp`.** Never look for, read, or print Spotify tokens, the keyring, `secret-tool`, or request headers, and never call the Spotify Web API directly.
- **Playback commands act on what the user hears.** Run `play`, `pause`, `next`, `prev`, `seek`, `volume`, `shuffle`, `repeat`, and `queue` (with URIs) only when requested. Read-only commands (`status`, `vibe`, `stats`, `recent`, `queue` with no URIs, `search`, `playlists`) are always safe.
- **`volume` is the player's own volume.** Never change system/PipeWire volume instead.
- **Dry-run playlist writes.** Before making or filling a playlist, run it with `--dry-run`, verify the tracks, then run it once. Do not retry after an error or timeout before checking `omamp playlists`.
- **New playlists are private.** Pass `--public` only when explicitly asked. There is no delete command.
- **Keep live DJ queueing (`queue`) separate from saved playlists (`playlist create`).** Only create a playlist when asked for a saved playlist.
- **Be honest about "unheard".** Local history starts the day omAmp was installed and only records what played while the shell was running. Say so, and pass `--include-saved` so Liked Songs count as heard.
- **Ratings and notes belong to the user.** Only set `--rate` / `--note` when told to, never by guess.

## Commands

```sh
omamp status --json                                # song, position, volume, device, play count, stars
omamp play [WHAT …]                                # resume, or play a spotify: address, a file, a folder, a YouTube link or a playlist
omamp pause | toggle | next | prev
omamp seek 90            omamp volume 40
omamp shuffle on|off     omamp repeat off|track|context
omamp queue --json                                 # read currently playing + upcoming queue
omamp queue spotify:track:ID FILE YOUTUBE_LINK … [--from-stdin] [--dry-run]   # cut in right after current song, in exact order
omamp recent --limit 20 --json                     # recent vibe: Spotify recently-played, or local history + newest Liked Songs
omamp vibe --limit 15 --since 7d --json            # one-shot DJ room read: status + queue + recent + local stats in parallel

omamp stats --top 25 --recent 10 --skips 5 --since 30d --artist "Name" --json
omamp smart most-played|recently-played|five-star|top-rated|most-skipped|forgotten-favorites --limit 50 --json
omamp track "words or ID" --json                   # one song's plays, skips, stars, and note
omamp track ID --rate 5 --note "the bass line"

omamp search "q1" --source all|spotify|local|youtube --json   # Spotify alone when --source is left out
omamp local scan [FOLDER]                          # read new and changed files; a FOLDER is watched from then on. A terminal shows progress; --json stays quiet
omamp local list --limit 50 --json
omamp yt search "words" --limit 10 --json
omamp yt import LINK [--name "Name"]               # a YouTube playlist, kept as a playlist here

omamp search "q1" ["q2" …] [--from-stdin] --type track|artist|album|playlist --limit 10 --json
omamp playlists --json
omamp playlist tracks "Name or ID" --json
omamp unheard --tracks-json FILE|- [--include-saved] [--refresh-saved] --json
omamp unheard --playlist "Name" --json
omamp playlist create "Name" --desc "…" --tracks URI,URI [--from-stdin] --dry-run
omamp playlist add "Name or ID" URI … --dry-run
omamp playlist create "Name" --mixed               # kept on this computer, takes songs from anywhere
omamp playlist add "Name" FILE YOUTUBE_LINK spotify:track:ID …
omamp playlist export "Name" FILE.m3u8
omamp db-path                                      # local SQLite file (tracks and plays tables; read-only)
```

A play counts after 30 seconds (or half of a short track). A skip is a track left between 2 and 20 seconds in. Remasters and alternate releases of the same artist + title count as heard.

## Files, YouTube and Spotify together

- `status` says who plays now in `source` (`spotify`, `local` or `youtube`). With `ownQueue: true` the player keeps the queue itself, and `queue` in `status` lists what comes next from all three.
- A list of Spotify songs alone stays Spotify's own. As soon as a file or a YouTube song is played or queued, the player hands each song to whoever can play it, one after the other.
- A YouTube song has the address `yt:VIDEO_ID`, a file `file:///…`, a playlist kept here `omamp:playlist:N`. Every command takes these as well as links and plain paths, so what `search --json` gives as `uri` can go straight into `play`, `queue` or `playlist add`.
- When the user does not say where from: `search --source all`. For files the user owns: `--source local`, it answers in milliseconds.
- `playlist create` without `--mixed` makes a private playlist on Spotify, which takes Spotify songs only.
- The equalizer changes the sound of files and YouTube. With Spotify it only moves.
- The keyboard's media keys reach Spotify only. For a file or a YouTube song use the player or `omamp`.
- YouTube needs `yt-dlp`. "Updating yt-dlp often helps" means just that; ask before updating it.

## DJ for me (fast two-stage live queueing, separate from playlists)

Triggers: *"DJ for me"*, *"keep this vibe going"*, *"queue up some tracks"*, *"let's play some Bossa Nova"*.

Optimize for **fast time-to-first-audio** without sacrificing curation quality — never leave the user sitting in dead air while searching 15 tracks.

### Stage 1 — Instant Needle Drop (when paused/idle or switching to a named genre/vibe)
1. **Quick room read (~0.5s):** Run `omamp vibe --limit 15 --since 7d --json` (one parallel call returning `status`, `queue`, `recent`, and local `stats`).
2. **If paused/idle OR the user asked to start a specific genre/mood right now:**
   - Pick **1** sure-fire anchor opener matching the request (not in `stats.skipped` or `recent`), search just that 1 track (`omamp search "…" --limit 3 --json`), and start it immediately:
     ```sh
     omamp play FIRST_URI
     ```
   - Music is now playing in ~2–3 seconds, giving a 2–3 minute runway while Track #1 rolls.

### Stage 2 — Crate-Dig & Queue Tracks #2–8 (or #1–8 if already playing & keeping the vibe)
1. **Batch-search in parallel:** Pass 10–15 curated artist/track queries in **one** parallel command (never loop `omamp search` serially):
   ```sh
   omamp search "query 1" "query 2" "query 3" … --limit 3 --json | \
     omamp unheard --tracks-json - --include-saved --json
   ```
   `unheard --include-saved` uses a 10-minute local cache of Liked Songs (with parallel pagination on cold refresh). Blend ~70–80% fresh finds with deep-cut favorites unless 100% unheard was requested; skip alternate editions of already-saved songs, skipped tracks, and covers/karaoke.
2. **Queue cleanly in exact order (do NOT create a playlist):**
   ```sh
   omamp queue URI2 URI3 URI4 … --json
   ```
   `omamp queue` confirms each `POST /me/player/queue` sequentially so the setlist arrives in exact order and cuts straight into Spotify's priority queue ahead of playlist/radio tracks.
   *(If something is already playing and the user asked to keep the vibe going, queue all 5–8 tracks behind the current song without interrupting it.)*
3. **Drop the setlist:** Share a crisp numbered setlist (`Artist — Title`) and a one-liner on the flow, noting whether Track #1 started immediately or cuts in after the current track.

## Building an unheard playlist

Example: *"Cook me up a playlist of City Pop songs I haven't heard yet."*

1. Inspect taste: `omamp stats --top 25 --json`, `omamp smart five-star --json`, `omamp playlists --json`.
2. Gather a wide pool with parallel batch `omamp search` and/or `omamp playlist tracks`.
3. Filter out heard & liked songs:
   ```sh
   jq -s '[.[].tracks[]]' "$TMPDIR"/pool*.json | omamp unheard --tracks-json - --include-saved --json > "$TMPDIR/new.json"
   ```
4. Hand-pick 20–40 authentic tracks (cap 2–3 per artist, clean flow, no covers/karaoke).
5. Dry-run, verify, then create once:
   ```sh
   omamp playlist create "City Pop, unheard" --desc "Fresh City Pop picks" --from-stdin --dry-run --json < "$TMPDIR/pick.json"
   omamp playlist create "City Pop, unheard" --desc "Fresh City Pop picks" --from-stdin --json < "$TMPDIR/pick.json"
   ```
6. Report the playlist name, Spotify link, track count, and why those picks fit.

## Other common requests

- *"What did I play most this month?"* → `omamp stats --since 30d --top 10 --recent 0 --skips 0 --json`
- *"What do I keep skipping?"* → `omamp smart most-skipped --json`
- *"Play something I forgot about"* → `omamp smart forgotten-favorites --limit 20 --json`, `play` Track #1, `queue` the rest.
- *"Five stars for this one"* → `omamp status --json` for `trackId`, then `omamp track ID --rate 5`.

## Troubleshooting

- **"too old for omamp, or is off":** The Omarchy shell started before omAmp was loaded — restart the shell.
- **"omarchy-shell is not running":** No active Omarchy desktop session.
- **"Spotify is not connected":** Sign in to Spotify inside the omAmp player first.
