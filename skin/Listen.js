.pragma library
// How listening turns into plays: counts real time while a song plays, whatever is done to its
// position, and says when a stretch is to be written down. Pure; WinampHistory gives it the time.

var CAP = 4500         // most one step can add: a computer that slept did not listen
var GRACE = 4000       // a song gone for less than this was never left (players flicker between two)
var STALE = 1800000    // picked up again after half an hour is a new play
var BLIP = 2000

function enough(length) { return length > 0 ? Math.max(1, Math.min(30000, Math.floor(length * 0.5))) : 30000 }
function fresh() { return { one: null, parked: null, parkedAt: 0, at: 0, was: false, serial: 0 } }

function begin(state, now, seen) {
  return { key: seen.id + ":" + Math.floor(now) + ":" + (++state.serial), id: seen.id, song: seen.song || ({}), length: seen.length || 0,
    started: now, ended: now, listened: 0, told: -1, place: seen.place || 0, back: 0 }
}
function event(one) {
  var out = { event_key: one.key, track_id: one.id, listened_ms: Math.round(one.listened), duration_ms: Math.round(one.length),
    started_at: Math.floor(one.started / 1000), ended_at: Math.floor(one.ended / 1000) }
  for (var name in one.song) out[name] = one.song[name]
  return out
}
function tell(events, one) {
  if (!one || one.listened <= 0 || one.listened === one.told || one.listened < BLIP && one.listened < enough(one.length)) return
  one.told = one.listened
  events.push(event(one))
}

// seen: { id, playing, place, length, song }, times in milliseconds. Returns what to write down.
function move(state, now, seen) {
  var events = [], gap = state.at ? Math.max(0, Math.min(CAP, now - state.at)) : 0
  if (!state.was) gap = 0
  state.at = now
  state.was = seen.playing === true && !!seen.id
  if (state.parked && Math.abs(now - state.parkedAt) > GRACE) { tell(events, state.parked); state.parked = null }

  if (state.one && state.one.id !== seen.id) {
    // The song before heard the time up to here.
    state.one.listened += gap
    if (gap) state.one.ended = now
    gap = 0
    var back = state.parked && state.parked.id === seen.id ? state.parked : null
    if (!back) tell(events, state.parked)
    state.parked = state.one
    state.parkedAt = now
    state.one = back
  } else if (!state.one && state.parked && state.parked.id === seen.id) {
    state.one = state.parked
    state.parked = null
  }
  if (!seen.id) return events
  if (state.one && state.one.listened > 0 && now - state.one.ended > STALE) { tell(events, state.one); state.one = null; gap = 0 }
  if (!state.one) { state.one = begin(state, now, seen); gap = 0 }

  var one = state.one, place = Math.max(0, seen.place || 0)
  if (seen.length > 0) one.length = seen.length
  if (seen.song) one.song = seen.song
  if (!gap) return events
  // Standing still at its end, or while it waits for sound, a song is not heard.
  var still = place > 0 && place === one.place
  // Heard far enough and then from the top: played again. Seen twice, as a place can flicker.
  var again = one.listened >= enough(one.length) && place < 6000 && one.place - place > Math.min(10000, one.length > 0 ? one.length / 2 : 10000)
  if (again && ++one.back >= 2) {
    one.listened += one.over
    tell(events, one)
    one = state.one = begin(state, now - gap, seen)
  } else if (again) {
    one.over = gap
    one.ended = now
    return events
  } else {
    if (one.back) one.listened += one.over
    one.back = 0
  }
  one.place = place
  if (!still) { one.listened += gap; one.ended = now }
  // Written down the moment it counts, so nothing that happens later can lose it.
  if (one.told < 0 && one.listened >= enough(one.length)) tell(events, one)
  return events
}
// The player goes away: everything not written yet.
function close(state) {
  var events = []
  tell(events, state.parked)
  tell(events, state.one)
  state.parked = state.one = null
  state.was = false
  return events
}
