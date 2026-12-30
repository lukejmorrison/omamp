#!/usr/bin/env python3
"""A small music folder made with ffmpeg: make-music.py FOLDER. Three albums' worth of formats with
tags and covers, names that try to be commands, and files that are not music at all."""
import os, subprocess, sys

root = os.path.abspath(sys.argv[1])


def tone(path, seconds=4, hertz=440, tags=(), cover="", more=()):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    say = ["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=%d:duration=%s:sample_rate=44100" % (hertz, seconds)]
    if cover:
        say += ["-i", cover, "-map", "0:a", "-map", "1:v", "-c:v", "mjpeg", "-disposition:v", "attached_pic"]
    for name, value in dict(tags).items():
        say += ["-metadata", "%s=%s" % (name, value)]
    subprocess.run(say + list(more) + ["-ac", "2", "file:" + path], check=True)


if sys.argv[2:] == ["formats"]:
    # Every kind of file the player says it takes, one of each.
    for kind, how in {"mp3": (), "wav": (), "flac": (), "ogg": ("-c:a", "libvorbis"), "oga": ("-c:a", "libopus"), "opus": ("-c:a", "libopus"), "m4a": (), "m4b": ("-f", "ipod"), "aac": (), "wma": (), "aiff": (), "aif": (),
                      "alac": ("-c:a", "alac", "-f", "ipod"), "mka": ("-c:a", "flac"), "wv": (), "weba": ("-c:a", "libopus", "-f", "webm"), "caf": ()}.items():
        tone("%s/Größe & 音 100%% #%s.%s" % (root, kind, kind), 2, 440, {"title": "In " + kind}, more=how)
    sys.exit()
os.makedirs(root, exist_ok=True)
cover = os.path.join(root, ".cover.png")
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc2=size=600x400:rate=1", "-frames:v", "1", "file:" + cover], check=True)
tone(root + "/Neon/01 First.flac", 6, 440, {"title": "First Light", "artist": "The Night Clerks", "album": "Neon", "track": "1/3"}, cover)
tone(root + "/Neon/02 Second.mp3", 4, 550, {"title": "Second Shift", "artist": "The Night Clerks", "album": "Neon", "track": "2"}, cover, ("-id3v2_version", "3", "-b:a", "192k"))
tone(root + "/Neon/03 Third.wav", 4, 660, {"title": "Third Rail", "artist": "The Night Clerks", "album": "Neon"})
tone(root + "/夏祭り/01 真夜中のラムネ.opus", 4, 330, {"title": "真夜中のラムネ", "artist": "ネオン通り", "album": "夏祭り"}, more=("-c:a", "libopus"))
tone(root + "/夏祭り/02 りんご飴.ogg", 4, 350, {"title": "りんご飴", "artist": "金魚すくい", "album": "夏祭り"}, more=("-c:a", "libvorbis"))
subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "file:" + cover, "file:" + root + "/夏祭り/cover.jpg"], check=True)
tone(root + "/Lime & Soda - Counter Seat.m4a", 4, 500)
tone(root + "/odd/$(touch pwned); rm -rf ~ `id` 'q' \"dq\".mp3", 3, 600)
tone(root + "/odd/--help.mp3", 3, 610)
tone(root + "/odd/new\nline #1 100%?.wav", 3, 620)
open(root + "/odd/broken.mp3", "wb").write(os.urandom(5000))
open(root + "/odd/empty.flac", "wb").close()
open(root + "/odd/words.mp3", "w").write("#EXTM3U\nhttp://example.invalid/evil.mp3\n")
open(root + "/odd/notes.txt", "w").write("not music")
os.path.lexists(root + "/odd/loop") or os.symlink(root, root + "/odd/loop")
os.path.lexists(root + "/odd/gone.mp3") or os.symlink("/nowhere/at/all.mp3", root + "/odd/gone.mp3")
open(root + "/list.m3u8", "w").write("#EXTM3U\n#EXTINF:6,The Night Clerks - First Light\nNeon/01 First.flac\n夏祭り/01 真夜中のラムネ.opus\n../../../../etc/passwd\n#EXTINF:213,Rick Astley - Never Gonna Give You Up\nhttps://youtu.be/dQw4w9WgXcQ\nhttp://example.invalid/x.mp3\n")
