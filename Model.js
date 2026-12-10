.pragma library

// Display helpers for the widget. The status file written by `bin/ai-usage` already holds each
// account's headline and bar text; this only turns numbers into what the panel shows. Pure
// functions, so tests can run them in Node.

// A JS array, or a list QML hands back from a property or a model (a sequence wrapper, for
// which Array.isArray is false).
function isList(value) {
  return Array.isArray(value) || (!!value && typeof value === "object" && typeof value.length === "number")
}

function toList(value) {
  return isList(value) ? value : []
}

// Below 75% a meter is normal, from 75% a warning, and from 90% critical.
function level(percent) {
  var value = Number(percent)
  if (!isFinite(value)) return "normal"
  if (value >= 90) return "critical"
  if (value >= 75) return "warning"
  return "normal"
}

function clampPercent(value) {
  var number = Number(value)
  if (!isFinite(number)) return 0
  return Math.max(0, Math.min(100, number))
}

// Rounds half up, like the CLI, so "42%" reads the same in the bar, the panel, and the terminal.
function percentText(value) {
  return Math.floor(clampPercent(value) + 0.5) + "%"
}

// Whole days, hours, and minutes until `resetsAtSec` (epoch seconds), never negative.
function untilParts(resetsAtSec, nowMs) {
  var seconds = Math.max(0, Math.floor(Number(resetsAtSec) - nowMs / 1000))
  if (!isFinite(seconds)) seconds = 0
  return {
    days: Math.floor(seconds / 86400),
    hours: Math.floor(seconds % 86400 / 3600),
    minutes: Math.floor(seconds % 3600 / 60)
  }
}

// "2d 3h", "4h 12m", or "12m".
function untilText(resetsAtSec, nowMs) {
  var parts = untilParts(resetsAtSec, nowMs)
  if (parts.days > 0) return parts.days + "d " + parts.hours + "h"
  if (parts.hours > 0) return parts.hours + "h " + parts.minutes + "m"
  return parts.minutes + "m"
}

// How far through its window a limit is, 0 to 1, from its period and reset time; null when
// either is unknown.
function elapsedFraction(window, nowMs) {
  if (!window) return null
  var period = Number(window.period)
  var reset = Number(window.resetsAt)
  if (!(period > 0) || !(reset > 0) || !isFinite(period) || !isFinite(reset)) return null
  var fraction = 1 - (reset - nowMs / 1000) / period
  return isFinite(fraction) ? Math.max(0, Math.min(1, fraction)) : null
}

// Pace against an even rate: { expected, runsOutInSec }. `expected` is the percent an even rate
// would have used by now; `runsOutInSec` is when the current rate reaches 100%, only when that
// comes before the reset. Early in a window one burst projects wildly, so that waits until a
// tenth of it has passed. null without a period and reset time.
function pace(window, nowMs) {
  var fraction = elapsedFraction(window, nowMs)
  if (fraction === null) return null
  var used = clampPercent(window.usedPercent)
  var result = { expected: fraction * 100, runsOutInSec: null }
  var period = Number(window.period)
  var untilReset = Number(window.resetsAt) - nowMs / 1000
  var elapsed = period - untilReset
  if (elapsed * 10 >= period && untilReset > 0 && used > 0 && used < 100) {
    var untilFull = (100 - used) * elapsed / used
    if (untilFull < untilReset) result.runsOutInSec = untilFull
  }
  return result
}

// "2d 3h", "4h 12m", or "12m" for a number of seconds.
function durationText(seconds) {
  return untilText(seconds, 0)
}

// How long ago `atSec` was, coarsely: { unit: "now" | "m" | "h" | "d", value }.
function age(atSec, nowMs) {
  var seconds = Math.max(0, Math.floor(nowMs / 1000 - Number(atSec)))
  if (!isFinite(seconds) || seconds < 60) return { unit: "now", value: 0 }
  if (seconds < 3600) return { unit: "m", value: Math.floor(seconds / 60) }
  if (seconds < 86400) return { unit: "h", value: Math.floor(seconds / 3600) }
  return { unit: "d", value: Math.floor(seconds / 86400) }
}

// "you@example.com · Max", leaving out what isn't known.
function metaLine(snapshot) {
  if (!snapshot) return ""
  var parts = []
  if (snapshot.identity) parts.push(String(snapshot.identity))
  if (snapshot.plan) parts.push(String(snapshot.plan))
  return parts.join(" · ")
}

// The bar's content in config order: one segment per account and a separator between groups.
function segments(accounts) {
  var out = []
  var list = toList(accounts)
  for (var i = 0; i < list.length; i++) {
    var entry = list[i] || {}
    if (i > 0 && (entry.group || null) !== ((list[i - 1] || {}).group || null)) out.push({ kind: "separator", key: "sep-" + i })
    out.push({
      kind: "account",
      key: String(entry.id || i),
      index: i,
      provider: entry.provider === "codex" ? "codex" : "claude",
      text: String(entry.menuText || "–"),
      level: entry.headline ? level(entry.headline.usedPercent) : "normal"
    })
  }
  return out
}

// Indexes (into `segments`) of Claude accounts whose bar text changed to a real value, so their
// mascots can celebrate. Only meaningful while the account list keeps its shape.
function changedClaudeSegments(previous, next) {
  var out = []
  if (!isList(previous) || !isList(next) || previous.length !== next.length) return out
  for (var i = 0; i < next.length; i++) {
    var a = previous[i], b = next[i]
    if (!a || !b || a.kind !== "account" || b.kind !== "account") continue
    if (a.provider !== "claude" || b.provider !== "claude" || a.key !== b.key) continue
    if (a.text !== b.text && b.text !== "–") out.push(i)
  }
  return out
}

// Whether the group header goes above account `index`.
function startsGroup(accounts, index) {
  var entry = accounts[index] || {}
  if (!entry.group) return false
  return index === 0 || ((accounts[index - 1] || {}).group || null) !== entry.group
}

// Pulls named colors out of an Omarchy theme's colors.toml (`green = "#608f76"`).
function themeColors(text) {
  var out = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var match = lines[i].match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"(#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?)"\s*(?:#.*)?$/)
    if (match) out[match[1]] = match[2]
  }
  return out
}

// The status file, checked enough that a hand-edited or truncated one can't break the panel.
function parseStatus(text) {
  var data
  try {
    data = JSON.parse(String(text || ""))
  } catch (error) {
    return null
  }
  if (!data || typeof data !== "object" || data.version !== 1) return null
  if (!isList(data.accounts)) data.accounts = []
  data.accounts = data.accounts.filter(function(entry) { return entry && typeof entry === "object" })
  return data
}

// Fills %1, %2, … in one pass, so a value that itself holds "%2" stays as it is (String.arg
// fills one placeholder at a time and would fill it).
function format(template, values) {
  return String(template).replace(/%(\d)/g, function(whole, n) {
    var value = values[Number(n) - 1]
    return value === undefined ? whole : String(value)
  })
}

// The free limit resets an account still holds (Codex), soonest to expire first, without any that
// expired since the last fetch.
function availableResets(snapshot, nowMs) {
  var credits = snapshot ? toList(snapshot.resetCredits) : []
  var out = []
  for (var i = 0; i < credits.length; i++) {
    var credit = credits[i]
    if (!credit || typeof credit !== "object") continue
    var expires = Number(credit.expiresAt)
    var known = credit.expiresAt !== null && credit.expiresAt !== undefined && isFinite(expires) && expires > 0
    if (known && expires * 1000 <= nowMs) continue
    out.push({ title: credit.title ? String(credit.title) : "", expiresAt: known ? expires : null })
  }
  return out
}

// A reset is about to go to waste within this long.
var RESET_EXPIRY_WARNING_SEC = 24 * 3600

// A notification's body is markup; account names and limit labels are text.
function escapeMarkup(text) {
  return String(text || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

var ALERT_RANK = { pace: 1, critical: 2, full: 3 }

// What is worth a notification in fresh usage (a cached copy is old news): a limit used up, one
// at 90% or more, and a weekly or longer one at least half used that is on pace to run out
// before it resets; and a free reset that expires unused within a day. Each has a key naming the
// account, the limit and its window (or the reset), so it is sent once; `covers` also holds the
// keys of the milder alerts it makes moot.
function alerts(accounts, nowMs) {
  var out = []
  var list = toList(accounts)
  for (var i = 0; i < list.length; i++) {
    var entry = list[i] || {}
    var snapshot = entry.snapshot
    if (!snapshot || snapshot.staleReason) continue
    var windows = toList(snapshot.windows)
    for (var j = 0; j < windows.length; j++) {
      var window = windows[j] || {}
      var used = clampPercent(window.usedPercent)
      var kind = used >= 100 ? "full" : (used >= 90 ? "critical" : "")
      var pacing = pace(window, nowMs)
      if (!kind && used >= 50 && Number(window.period) >= 86400 && pacing && pacing.runsOutInSec !== null) kind = "pace"
      if (!kind) continue
      var reset = Number(window.resetsAt) > 0 ? Number(window.resetsAt) : null
      // Rounded, so a reset time that wobbles by seconds between fetches is still one window.
      var base = String(entry.id || i) + "|" + String(window.label || "") + "|"
        + (reset === null ? "-" : Math.round(reset / 600))
      var covers = []
      for (var other in ALERT_RANK) {
        if (ALERT_RANK[other] <= ALERT_RANK[kind]) covers.push(base + "|" + other)
      }
      out.push({ key: base + "|" + kind, covers: covers, kind: kind, index: i, window: window,
                 expiresAtSec: reset, runsOutInSec: pacing ? pacing.runsOutInSec : null })
    }
    // A free reset that will expire unused within a day.
    var resets = availableResets(snapshot, nowMs)
    for (var r = 0; r < resets.length; r++) {
      var expires = resets[r].expiresAt
      if (expires === null || expires - nowMs / 1000 > RESET_EXPIRY_WARNING_SEC) continue
      var resetKey = String(entry.id || i) + "|reset|" + Math.round(expires / 600)
      out.push({ key: resetKey, covers: [resetKey], kind: "resetExpiring", index: i, window: null, credit: resets[r],
                 expiresAtSec: expires, runsOutInSec: null })
    }
  }
  return out
}

// Alert keys already sent (key -> the window's reset, or null), less those whose window ended
// more than an hour ago.
function pruneSent(sent, nowMs) {
  var out = {}
  for (var key in sent) {
    var until = sent[key]
    if (until === null || until === undefined || Number(until) * 1000 + 3600000 > nowMs) out[key] = until
  }
  return out
}
