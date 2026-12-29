import QtQuick
import QtTest
import ".."

TestCase {
  id: testCase
  name: "Removals"

  QtObject {
    id: fake
    property bool playlistActionBusy: false
    property string lastError: ""
    property var selectedPlaylist: ({ id: "one" })
    property var calls: []
    property string failWith: ""
    function removePlaylistItem(item, playlist) {
      lastError = ""
      calls = calls.concat([playlist.id + ":" + item.playlistPosition])
      playlistActionBusy = true
    }
    function finish() { playlistActionBusy = false; lastError = failWith }
  }
  Removals { id: removals; service: fake; wait: 60 }

  function song(position) {
    return { uri: "spotify:track:same", playlistPosition: position, playlistSnapshot: "r1" }
  }
  function init() {
    removals.undo(); removals.fail()
    fake.calls = []; fake.failWith = ""; fake.lastError = ""; fake.playlistActionBusy = false
  }

  function test_undo_sends_nothing() {
    verify(removals.add(song(2), fake.selectedPlaylist))
    verify(removals.hides(song(2)))
    verify(!removals.hides(song(3)))
    compare(removals.undo().length, 1)
    verify(!removals.hides(song(2)))
    wait(120)
    compare(fake.calls.length, 0)
  }
  function test_last_position_goes_first() {
    removals.add(song(2), fake.selectedPlaylist)
    removals.add(song(7), fake.selectedPlaylist)
    removals.add(song(4), fake.selectedPlaylist)
    compare(fake.calls.length, 0)
    tryCompare(fake, "playlistActionBusy", true)
    compare(removals.undo().length, 0)
    fake.finish(); tryVerify(function() { return fake.calls.length === 2 })
    fake.finish(); tryVerify(function() { return fake.calls.length === 3 })
    fake.finish(); tryCompare(removals, "sending", false)
    compare(fake.calls.join(), "one:7,one:4,one:2")
  }
  function test_refusal_brings_songs_back() {
    removals.add(song(2), fake.selectedPlaylist)
    removals.add(song(5), fake.selectedPlaylist)
    removals.flush()
    fake.failWith = "No"
    fake.finish()
    tryCompare(removals, "sending", false)
    compare(fake.calls.length, 1)
    verify(!removals.hides(song(2)))
    verify(!removals.hides(song(5)))
  }
  function test_leaving_the_playlist_sends_now() {
    removals.wait = 60000
    removals.add(song(1), fake.selectedPlaylist)
    fake.selectedPlaylist = { id: "two" }
    compare(fake.calls.join(), "one:1")
    fake.selectedPlaylist = { id: "one" }
    removals.wait = 60
  }
  function test_song_without_a_place_is_refused() {
    verify(!removals.add({ uri: "x" }, fake.selectedPlaylist))
  }
}
