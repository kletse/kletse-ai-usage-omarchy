import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The panel's content: the hero with refresh and edit, any problem with the config, and a card
// per account with every limit. Actions are signals, so the widget decides what they do.
Column {
  id: root

  property var view: null

  signal refreshRequested()
  signal editRequested()
  // Every account at once: "session" or "week".
  signal usageTypeRequested(string usageType)

  readonly property color foreground: view ? view.foreground : "white"
  readonly property color dim: view ? view.dim : "gray"
  readonly property string fontFamily: view ? view.fontFamily : Style.font.family

  function t(key, fallback) {
    return view ? view.t(key, fallback) : fallback
  }

  spacing: Style.space(10)

  FigureMetrics {
    id: metrics
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
  }

  // Everything the panel shows is plain text, never markup.
  component PlainText: Text {
    textFormat: Text.PlainText
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    color: root.foreground
  }

  component Meter: Item {
    id: meter
    property real percent: 0
    // Where an even pace would be by now, in percent; negative when unknown.
    property real expected: -1
    implicitHeight: Math.max(4, Style.space(6))

    Rectangle {
      id: track
      anchors.fill: parent
      radius: height / 2
      color: Style.selectedFillFor(root.foreground, Commons.Color.accent)
    }

    Rectangle {
      anchors.left: track.left
      anchors.verticalCenter: track.verticalCenter
      height: track.height
      radius: track.radius
      width: track.width * Model.clampPercent(meter.percent) / 100
      color: root.view ? root.view.levelColor(meter.percent) : root.foreground
      Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    }

    // The pace mark: a little taller than the track, so it reads on the fill and off it. Not at
    // the very start of a window, where it would only mark the empty end.
    Rectangle {
      visible: meter.expected > 1
      width: Math.max(2, Style.space(2))
      height: track.height + Style.space(4)
      radius: width / 2
      anchors.verticalCenter: track.verticalCenter
      x: Math.max(0, Math.min(track.width - width, track.width * Model.clampPercent(meter.expected) / 100 - width / 2))
      color: root.foreground
    }
  }

  component WindowRow: Column {
    id: row
    property var window: ({})
    readonly property var pace: root.view ? Model.pace(row.window, root.view.nowMs) : null
    readonly property string runsOut: root.view ? root.view.runsOutText(row.window) : ""
    spacing: Style.space(4)

    Item {
      width: parent.width
      implicitHeight: Math.max(windowLabel.implicitHeight, windowPercent.implicitHeight)

      PlainText {
        id: windowLabel
        anchors.left: parent.left
        anchors.right: windowReset.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: String(row.window.label || "")
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }

      PlainText {
        id: windowReset
        anchors.right: windowPercent.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: root.view ? root.view.resetText(row.window) : ""
        color: root.dim
        font.pixelSize: Style.font.bodySmall

        HoverHandler { id: resetHover }
        PanelToolTip {
          visible: resetHover.hovered && windowReset.text !== ""
          text: root.view ? root.view.resetTooltip(row.window) : ""
          fontFamily: root.fontFamily
        }
      }

      TextMetrics {
        id: percentMetrics
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        text: "100%"
      }

      PlainText {
        id: windowPercent
        width: Math.ceil(percentMetrics.advanceWidth)
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: Model.percentText(row.window.usedPercent)
        font.pixelSize: Style.font.bodySmall
        font.bold: true

        HoverHandler { id: percentHover }
        PanelToolTip {
          visible: percentHover.hovered && text !== ""
          implicitWidth: Math.min(implicitContentWidth + leftPadding + rightPadding, Style.space(300))
          text: root.view ? root.view.paceTooltip(row.window) : ""
          fontFamily: root.fontFamily
        }
      }
    }

    Meter {
      width: parent.width
      percent: Number(row.window.usedPercent) || 0
      expected: row.pace ? row.pace.expected : -1
    }

    PlainText {
      visible: !!row.window.detail
      width: parent.width
      text: String(row.window.detail || "")
      color: root.dim
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    // Said in the meter's color once it warns, and quietly before that.
    PlainText {
      visible: row.runsOut !== ""
      width: parent.width
      text: row.runsOut
      color: !root.view ? root.foreground
        : (Model.level(row.window.usedPercent) === "normal" ? root.dim : root.view.levelColor(row.window.usedPercent))
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }

  // A free limit reset the account holds (Codex), and when it expires: in the warning color
  // when that is close, so it isn't wasted.
  component ResetRow: Item {
    id: resetRow
    property var credit: ({})
    readonly property bool soon: !!root.view && root.view.resetExpiresSoon(resetRow.credit)
    implicitHeight: Math.max(resetIcon.implicitHeight, resetName.implicitHeight, resetExpiry.implicitHeight)

    PlainText {
      id: resetIcon
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: "󰦛"
      color: root.dim
      font.pixelSize: Style.font.bodySmall
    }

    PlainText {
      id: resetName
      anchors.left: resetIcon.right
      anchors.leftMargin: Style.space(6)
      anchors.right: resetExpiry.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: root.view ? root.view.resetTitle(resetRow.credit) : ""
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    PlainText {
      id: resetExpiry
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: root.view ? root.view.resetExpiryText(resetRow.credit) : ""
      color: resetRow.soon && root.view ? root.view.warningColor : root.dim
      font.pixelSize: Style.font.bodySmall

      HoverHandler { id: expiryHover }
      PanelToolTip {
        visible: expiryHover.hovered && text !== ""
        text: root.view ? root.view.resetExpiryTooltip(resetRow.credit) : ""
        fontFamily: root.fontFamily
      }
    }
  }

  // One side of the Session / Week switch: the chosen side is filled.
  component UsageTypeSegment: Rectangle {
    id: segment
    property string usageType: "session"
    property string label: ""
    property string tooltip: ""
    readonly property bool selected: !!root.view && root.view.usageType === segment.usageType
    readonly property bool hot: segmentMouse.containsMouse && !selected
    implicitWidth: segmentText.implicitWidth + Style.space(14)
    radius: Math.max(0, Style.cornerRadius - Style.space(2))
    color: selected ? Style.selectedFillFor(root.foreground, Commons.Color.accent)
      : (hot ? Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent")

    PlainText {
      id: segmentText
      anchors.centerIn: parent
      text: segment.label.toUpperCase()
      color: segment.selected || segment.hot ? root.foreground : root.dim
      font.pixelSize: Style.font.caption
      font.bold: true
      font.letterSpacing: 0.8
    }

    MouseArea {
      id: segmentMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: segment.selected ? Qt.ArrowCursor : Qt.PointingHandCursor
      onClicked: if (!segment.selected) root.usageTypeRequested(segment.usageType)
    }

    PanelToolTip {
      visible: segmentMouse.containsMouse
      implicitWidth: Math.min(implicitContentWidth + leftPadding + rightPadding, Style.space(300))
      text: segment.tooltip
      fontFamily: root.fontFamily
    }
  }

  component AccountCard: Rectangle {
    id: card
    property var entry: ({})
    readonly property var snapshot: entry.snapshot || null
    readonly property var windows: snapshot ? Model.toList(snapshot.windows) : []
    readonly property var resets: root.view ? Model.availableResets(snapshot, root.view.nowMs) : []
    readonly property bool claude: entry.provider !== "codex"

    implicitHeight: cardColumn.implicitHeight + Style.space(12) * 2
    radius: Style.cornerRadius
    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.055)
    border.width: Style.spacing.hairline
    border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)

    Column {
      id: cardColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(12)
      spacing: Style.space(8)

      Item {
        width: parent.width
        implicitHeight: Math.max(cardName.implicitHeight, headlineRow.implicitHeight)

        // The mark covers exactly the rows of the name's figures.
        ProviderIcon {
          id: cardIcon
          anchors.left: parent.left
          y: cardName.y + Math.floor(cardName.baselineOffset) - metrics.figureHeight
          provider: card.claude ? "claude" : "codex"
          figureHeight: metrics.figureHeight
          color: root.foreground
          colorful: !root.view || root.view.colorMascot
          orange: root.view ? root.view.claudeOrange : "#d97757"
        }

        PlainText {
          id: cardName
          anchors.left: cardIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.right: headlineRow.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: metrics.offset
          text: String(card.entry.name || "")
          font.bold: true
          elide: Text.ElideRight
        }

        Row {
          id: headlineRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          PlainText {
            id: headlineText
            visible: !!card.snapshot
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: metrics.offset
            text: card.entry.headline ? Model.percentText(card.entry.headline.usedPercent) : "–"
            color: card.entry.headline && root.view ? root.view.levelColor(card.entry.headline.usedPercent) : root.dim
            font.bold: true

            HoverHandler { id: headlineHover }
            PanelToolTip {
              visible: headlineHover.hovered && !card.entry.headline
              text: root.t("headlineMissing", "The usage shown in the bar is not reported for this account.")
              fontFamily: root.fontFamily
            }
          }
        }
      }

      PlainText {
        visible: text !== ""
        width: parent.width
        text: Model.metaLine(card.snapshot)
        color: root.dim
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideMiddle
      }

      Repeater {
        model: card.windows

        WindowRow {
          required property var modelData
          width: cardColumn.width
          window: modelData
        }
      }

      Repeater {
        model: card.resets

        ResetRow {
          required property var modelData
          width: cardColumn.width
          credit: modelData
        }
      }

      PlainText {
        visible: !!card.snapshot && card.windows.length === 0
        text: root.t("noLimits", "No limits reported")
        color: root.dim
        font.pixelSize: Style.font.bodySmall
      }

      PlainText {
        visible: !!root.view && root.view.isEntryStale(card.entry)
        text: card.snapshot && root.view ? root.view.ageText(card.snapshot.fetchedAt) : ""
        color: root.view ? root.view.warningColor : root.foreground
        font.pixelSize: Style.font.caption
      }

      PlainText {
        visible: !card.snapshot && !card.entry.error
        text: root.t("loading", "Loading…")
        color: root.dim
        font.pixelSize: Style.font.bodySmall
      }

      PlainText {
        visible: !!card.entry.error
        width: parent.width
        text: String(card.entry.error || "")
        color: root.view ? root.view.warningColor : root.foreground
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.WordWrap
      }
    }
  }

  // The header: when usage was last updated, then the Session / Week switch for what the bar
  // shows, and refresh and edit at the end. The type follows PanelHero's meta line.
  Item {
    width: parent.width
    implicitHeight: Math.max(updatedLabel.implicitHeight, usageTypeSwitch.implicitHeight, heroActions.implicitHeight)

    PlainText {
      id: updatedLabel
      anchors.left: parent.left
      anchors.right: usageTypeSwitch.left
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      text: (root.view ? root.view.updatedText() : "").toUpperCase()
      color: Qt.darker(root.foreground, 1.4)
      font.pixelSize: Style.font.caption
      font.bold: true
      font.letterSpacing: 1.2
      elide: Text.ElideRight
    }

    // One outline around both sides, as tall as the action buttons. Neither side is lit while
    // accounts disagree (hand-edited); either sets them all.
    BorderSurface {
      id: usageTypeSwitch
      visible: !!root.view && root.view.accounts.length > 0
      anchors.right: heroActions.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: switchRow.implicitWidth + Style.space(2) * 2
      implicitHeight: Style.space(22)
      radius: Style.cornerRadius
      color: "transparent"
      borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)

      Row {
        id: switchRow
        anchors.fill: parent
        anchors.margins: Style.space(2)

        UsageTypeSegment {
          height: parent.height
          usageType: "session"
          label: root.t("usageTypeSession", "Session")
          tooltip: root.t("usageTypeSessionTooltip", "Show each account's 5-hour session in the bar (S)")
        }

        UsageTypeSegment {
          height: parent.height
          usageType: "week"
          label: root.t("usageTypeWeek", "Week")
          tooltip: root.t("usageTypeWeekTooltip", "Show each account's overall weekly usage in the bar (W)")
        }
      }
    }

    Row {
      id: heroActions
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(4)

      PanelActionButton {
        iconText: "󰑐"
        tooltipText: root.t("actionRefresh", "Refresh now (R)")
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: !root.view || !root.view.refreshing
        onClicked: root.refreshRequested()
      }

      PanelActionButton {
        iconText: "󰏫"
        tooltipText: root.t("actionEdit", "Edit accounts (E)")
        foreground: root.foreground
        fontFamily: root.fontFamily
        onClicked: root.editRequested()
      }
    }
  }

  PlainText {
    visible: !!root.view && root.view.configError !== ""
    width: parent.width
    text: root.view ? root.view.configError : ""
    color: root.view ? root.view.urgent : root.foreground
    wrapMode: Text.WordWrap
  }

  PlainText {
    visible: !!root.view && root.view.refreshFailed
    width: parent.width
    text: root.t("refreshFailed", "Couldn't refresh. Run ai-usage refresh in a terminal to see why.")
    color: root.view ? root.view.urgent : root.foreground
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.WordWrap
  }

  PlainText {
    visible: !!root.view && !!root.view.status && root.view.configError === "" && root.view.accounts.length === 0
    width: parent.width
    text: root.t("empty", "No accounts yet. Add a Claude Code or Codex login with ai-usage add, or edit %1.")
      .arg(root.view && root.view.status ? String(root.view.status.configPath || "") : "")
    color: root.dim
    wrapMode: Text.WordWrap
  }

  Repeater {
    model: root.view ? root.view.accounts : []

    Column {
      id: accountBlock
      required property var modelData
      required property int index
      readonly property bool header: Model.startsGroup(root.view.accounts, index)
      width: root.width
      spacing: Style.space(6)
      topPadding: header && index > 0 ? Style.space(6) : 0

      PanelSectionHeader {
        visible: accountBlock.header
        text: String(accountBlock.modelData.group || "").toUpperCase()
        foreground: root.foreground
        fontFamily: root.fontFamily
      }

      AccountCard {
        width: parent.width
        entry: accountBlock.modelData
      }
    }
  }
}
