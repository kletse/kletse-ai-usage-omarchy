import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model
import "Mascot.js" as Clawd

// What the bar (UsageBar.qml) and the panel (UsageContent.qml) show and how it reads. The
// widget (Panel.qml) feeds it the live status; the screenshot renderer feeds it sample data.
QtObject {
  id: view

  // The status file written by `bin/ai-usage`, parsed by Model.parseStatus.
  property var status: null
  // A Commons.Translations for the plugin's i18n catalog.
  property var strings: null
  property double nowMs: Date.now()
  // Mascot animations: segment key -> { id, start (ms) }, and the clock they are drawn at.
  property var playing: ({})
  property double frameMs: Date.now()
  property bool refreshing: false
  property bool refreshFailed: false
  property int refreshIntervalSec: 300
  property bool colorMascot: true
  property bool vertical: false
  property color foreground: Commons.Color.foreground
  property color barForeground: Commons.Color.foreground
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family
  // Named colors from the theme's colors.toml (Model.themeColors).
  property var theme: ({})

  readonly property var accounts: status ? Model.toList(status.accounts) : []
  readonly property string configError: status && status.configError ? String(status.configError) : ""
  readonly property var barItems: Model.segments(accounts)
  readonly property var restingPose: Clawd.restingPose()
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color claudeOrange: "#d97757"
  // The theme's own green, yellow and red color the meters.
  readonly property color okColor: theme.green || foreground
  readonly property color warningColor: theme.yellow || theme.orange || Qt.tint(foreground, Qt.rgba(urgent.r, urgent.g, urgent.b, 0.5))
  readonly property color criticalColor: theme.red || urgent

  function t(key, fallback) {
    return strings ? strings.t(key, fallback) : fallback
  }

  function levelColor(percent) {
    var level = Model.level(percent)
    return level === "critical" ? criticalColor : (level === "warning" ? warningColor : okColor)
  }

  function poseFor(key, at) {
    var entry = playing[key]
    if (!entry) return restingPose
    var seconds = (at - entry.start) / 1000
    if (seconds < 0 || seconds >= Clawd.duration(entry.id)) return restingPose
    return Clawd.pose(entry.id, seconds)
  }

  function formatDate(seconds, format) {
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(seconds * 1000), format)
  }

  function updatedText() {
    if (refreshing) return t("refreshing", "Refreshing…")
    if (!status || !status.lastRefresh) return t("neverUpdated", "Not updated yet")
    return t("updated", "Updated %1").arg(formatDate(status.lastRefresh, "HH:mm"))
  }

  function ageText(atSec) {
    var age = Model.age(atSec, nowMs)
    if (age.unit === "now") return t("cachedJustNow", "Cached data from just now")
    return t("cachedAgo", "Cached data from %1 ago").arg(age.value + age.unit)
  }

  // A cached copy says so, and so does usage that hasn't been refreshed for a while (after
  // sleep, or while the endpoint keeps failing).
  function isStale(snapshot) {
    return !!snapshot && (!!snapshot.staleReason
      || nowMs / 1000 - Number(snapshot.fetchedAt) > Math.max(2 * refreshIntervalSec, 900))
  }

  // Whether account `index`'s numbers are old: a cached copy, a failed fetch, or a long gap.
  function isAccountStale(index) {
    var entry = accounts[index]
    return !!entry && !!entry.snapshot && (isStale(entry.snapshot) || entry.fetchFailed === true)
  }

  // The bar's number in the meters' colors once it warns; otherwise the bar's own text color.
  function barLevelColor(level) {
    return level === "critical" ? criticalColor : (level === "warning" ? warningColor : barForeground)
  }

  function paceTooltip(window) {
    var pace = Model.pace(window, nowMs)
    if (!pace) return ""
    var text = t("paceTooltip", "The mark is where an even pace would be by now: %1.").arg(Model.percentText(pace.expected))
    if (pace.runsOutInSec !== null) {
      text += "\n" + t("paceRunsOutTooltip", "At the current pace this runs out in about %1, %2 before it resets.")
        .arg(Model.durationText(pace.runsOutInSec))
        .arg(Model.durationText(Number(window.resetsAt) - nowMs / 1000 - pace.runsOutInSec))
    }
    return text
  }

  function runsOutText(window) {
    var pace = Model.pace(window, nowMs)
    if (!pace || pace.runsOutInSec === null) return ""
    return t("paceRunsOut", "Runs out in ~%1 at this pace").arg(Model.durationText(pace.runsOutInSec))
  }

  // MARK: Notifications (Model.alerts). The headline is plain text; the body is markup, so its
  // text is escaped.

  function alertHeadline(alert) {
    var entry = accounts[alert.index] || {}
    var name = String(entry.name || "")
    return entry.group ? Model.format(t("alertHeadlineGroup", "%1 · %2"), [name, String(entry.group)]) : name
  }

  function alertBody(alert) {
    if (alert.kind === "resetExpiring") {
      return Model.escapeMarkup(Model.format(t("alertResetExpiring", "%1 expires unused in %2."),
        [resetTitle(alert.credit), Model.untilText(alert.credit.expiresAt, nowMs)]))
    }
    var window = alert.window || {}
    var label = String(window.label || "")
    var text
    if (alert.kind === "full") {
      text = Model.format(t("alertFull", "%1 is used up."), [label])
    } else if (alert.kind === "critical") {
      text = Model.format(t("alertCritical", "%1 is at %2."), [label, Model.percentText(window.usedPercent)])
    } else {
      text = Model.format(t("alertPace", "%1 is at %2 and on pace to run out in about %3."),
                          [label, Model.percentText(window.usedPercent), Model.durationText(alert.runsOutInSec)])
    }
    if (window.resetsAt) {
      text += " " + (window.resetIsEstimate
        ? Model.format(t("alertResetAround", "It resets around %1."), [formatDate(window.resetsAt, "d MMMM")])
        : Model.format(t("alertResetIn", "It resets in %1."), [Model.untilText(window.resetsAt, nowMs)]))
    }
    return Model.escapeMarkup(text)
  }

  function alertGlyph(alert) {
    return alert.kind === "resetExpiring" ? "󰦛" : (alert.kind === "pace" ? "󰊚" : "󰡴")
  }

  // MARK: Free resets (Model.availableResets)

  // Within this long a reset's expiry is shown as a warning.
  readonly property int resetSoonSec: 2 * 86400

  function resetTitle(credit) {
    return credit && credit.title ? String(credit.title) : t("resetCreditUntitled", "Reset")
  }

  function resetExpiryText(credit) {
    if (!credit || credit.expiresAt === null) return t("resetCreditNoExpiry", "Expiry unknown")
    return Model.format(t("resetCreditExpires", "Expires in %1"), [Model.untilText(credit.expiresAt, nowMs)])
  }

  function resetExpiryTooltip(credit) {
    if (!credit || credit.expiresAt === null) return ""
    return Model.format(t("resetCreditExpiresTooltip", "Expires %1"), [formatDate(credit.expiresAt, "dddd d MMMM, HH:mm")])
  }

  function resetExpiresSoon(credit) {
    return !!credit && credit.expiresAt !== null && credit.expiresAt - nowMs / 1000 <= resetSoonSec
  }

  function resetText(window) {
    if (!window || !window.resetsAt) return ""
    if (window.resetIsEstimate) return t("resetEstimate", "↻ ~%1").arg(formatDate(window.resetsAt, "d MMM"))
    return t("resetIn", "↻ %1").arg(Model.untilText(window.resetsAt, nowMs))
  }

  function resetTooltip(window) {
    if (!window || !window.resetsAt) return ""
    var when = formatDate(window.resetsAt, "dddd d MMMM, HH:mm")
    return window.resetIsEstimate
      ? t("resetEstimateTooltip", "Resets around %1. The API doesn't say when, so the 1st is assumed.").arg(when)
      : t("resetTooltip", "Resets %1").arg(when)
  }

  function barTooltip() {
    if (configError !== "") return t("tooltipConfigError", "AI Usage: can't read the accounts file")
    if (accounts.length === 0) return t("tooltipNoAccounts", "AI Usage: no accounts configured")
    var lines = []
    for (var i = 0; i < accounts.length; i++) {
      var entry = accounts[i]
      var name = String(entry.name || "") + (entry.group ? " (" + entry.group + ")" : "")
      var what = entry.headline ? " · " + String(entry.headline.label || "") : ""
      var line = name + ": " + String(entry.menuText || "–") + what
      lines.push(isAccountStale(i) ? t("tooltipCached", "%1 (cached)").arg(line) : line)
    }
    return lines.join("\n")
  }
}
