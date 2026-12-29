import QtQuick
import QtTest
import "../skin/Listen.js" as Listen

TestCase {
  name: "Listen"
  // A made-up player: its clock is moved by hand.
  property var heard: null
  property double now: 0
  property var out: []
  property var at: ({})
  function init() { heard = Listen.fresh(); now = 1.7e12; out = []; at = { id: "a", playing: true, place: 0, length: 200000, song: { title: "A" } } }
  function look() { out = out.concat(Listen.move(heard, now, { id: at.id, playing: at.playing, place: at.place, length: at.length, song: { title: at.id } })) }
  function play(seconds, step) {
    for (var left = seconds * 1000; left > 0; left -= step || 2000) {
      var by = Math.min(left, step || 2000)
      now += by
      at.place = Math.min(at.length, at.place + by)
      look()
    }
  }
  function song(id, length) { at.id = id; at.place = 0; at.length = length || 200000; look() }
  function stop() { at.playing = false; look() }
  function last() { return out[out.length - 1] }
  function songs() { var best = ({}); out.forEach(function(e) { best[e.event_key] = e }); return Object.keys(best).map(function(k) { return best[k] }) }

  function test_a_whole_song() {
    look(); play(200); song("b"); play(6)
    compare(songs().length, 1)
    compare(out.length, 2) // when it counted, and when it ended
    compare(last().listened_ms, 200000)
    compare(last().track_id, "a")
    compare(last().title, "a")
  }
  function test_counted_at_once() {
    look(); play(28); compare(out.length, 0); play(2); compare(out.length, 1)
    compare(last().listened_ms, 30000)
  }
  function test_pauses_do_not_count() {
    look(); play(10); stop(); now += 600000; look(); at.playing = true; look(); play(10); stop()
    out = Listen.close(heard)
    compare(last().listened_ms, 20000)
  }
  function test_scrubbing_does_not_count() {
    look(); play(4); at.place = 150000; look(); play(4); at.place = 20000; look(); play(4)
    compare(Listen.close(heard)[0].listened_ms, 12000)
  }
  function test_played_again() {
    at.length = 60000
    look(); play(60); at.place = 0; look(); play(60); at.place = 0; play(60); song("b"); play(6)
    compare(songs().length, 3)
    songs().forEach(function(one) { verify(Math.abs(one.listened_ms - 60000) <= 4000, one.listened_ms) })
  }
  function test_one_odd_reading_is_no_replay() {
    look(); play(60); var real = at.place; at.place = 500; now += 2000; look(); at.place = real + 2000; play(20); song("b"); play(6)
    compare(songs().length, 1)
    compare(songs()[0].listened_ms, 82000)
  }
  function test_flicker_between_two_songs() {
    look(); play(20); song("b"); now += 300; look(); at.id = "a"; at.place = 20300; look(); now += 300; at.id = "b"; at.place = 600; look(); play(40)
    compare(songs().length, 2)
    compare(songs().map(function(one) { return one.track_id }).sort().join(), "a,b")
  }
  function test_fast_skips() {
    look()
    for (var i = 0; i < 100; i++) { song("s" + i); now += 100; look() }
    play(40); song("z"); play(6)
    compare(songs().length, 1)
    compare(songs()[0].track_id, "s99")
    // Three seconds each: every one of them is told.
    out = []
    for (i = 0; i < 100; i++) { song("t" + i); play(3, 1000) }
    song("end"); play(6)
    compare(songs().filter(function(one) { return one.track_id[0] === "t" }).length, 100)
  }
  function test_asleep() {
    look(); play(10); now += 8 * 3600000; look()
    out = out.concat(Listen.close(heard))
    compare(songs().length, 1)
    verify(songs()[0].listened_ms <= 10000 + Listen.CAP)
  }
  function test_next_morning_is_a_new_play() {
    look(); play(40); stop(); now += 9 * 3600000; at.playing = true; look(); play(40); song("b"); play(6)
    compare(songs().length, 2)
  }
  function test_standing_still_at_the_end() {
    at.length = 10000
    look(); play(10); now += 60000; look(); play(100)
    verify(songs()[0].listened_ms <= 12000)
  }
  function test_clock_set_back() {
    look(); play(10); now -= 3600000; look(); play(10); now += 7200000; look()
    out = out.concat(Listen.close(heard))
    var sum = 0
    songs().forEach(function(one) { sum += one.listened_ms })
    verify(sum > 0 && sum <= 20000 + Listen.CAP, sum)
  }
  // Whatever is done, in any order: never more than was played, and no key for two songs.
  function test_anything() {
    var seed = 7
    function dice(n) { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 65536) % n }
    for (var round = 0; round < 150; round++) {
      init()
      at.length = [0, 1, 900, 5000, 61000, 240000, 3600000][dice(7)]
      look()
      var real = 0
      for (var i = 0; i < 120; i++) {
        var what = dice(10)
        if (what < 5) { var by = [50, 700, 2000, 2000, 4000][dice(5)]; now += by; if (at.playing && at.id) real += by; if (at.playing) at.place += by; look() }
        else if (what === 5) { at.playing = !at.playing; look() }
        else if (what === 6) { at.place = dice(200) * 1000; look() }
        else if (what === 7) { at.id = ["a", "b", "c", ""][dice(4)]; at.place = 0; look() }
        else if (what === 8) look()
        else { at.place = 0; look() }
      }
      out = out.concat(Listen.close(heard))
      var keys = ({}), sum = 0
      out.forEach(function(one) {
        verify(!keys[one.event_key] || keys[one.event_key].track_id === one.track_id && keys[one.event_key].listened_ms < one.listened_ms, "only ever grows")
        verify(one.track_id !== "" && one.ended_at >= one.started_at)
        keys[one.event_key] = one
      })
      for (var key in keys) sum += keys[key].listened_ms
      verify(sum <= real + 1, sum + " of " + real)
    }
  }
}
