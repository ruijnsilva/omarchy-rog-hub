import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

BarWidget {
  id: root
  moduleName: "ruijnsilva.asus-rog"

  readonly property string homePath: String(Quickshell.env("HOME") || "")
  readonly property string controllerPath: root.homePath + "/.config/omarchy/plugins/ruijnsilva.asus-rog/controller.sh"
  readonly property color popupForeground: Color.popups.text
  readonly property color dimForeground: Color.muted

  property bool boostEnabled: false
  property string cpuTemp: ""
  property string gpuTemp: ""
  property string cpuRpm: ""
  property string gpuRpm: ""
  property string fanMode: "default"
  property string activeProfile: "Quiet"
  property string gpuMode: "Integrated"
  property string gpuPwr: "off"
  property string animeMode: "off"
  property bool animeAuto: false
  property bool hasAnime: false
  property bool hasAsusctl: false
  property bool popupOpen: false
  property bool refreshPending: false

  readonly property string fanModeLabel: {
    if (root.fanMode === "cool") return "Aggressive"
    if (root.fanMode === "silent") return "Silent"
    if (root.fanMode === "turbo") return "Turbo (100%)"
    return "ASUS Default"
  }

  readonly property string tooltipText: "ASUS ROG Hub (" + root.activeProfile + ")\n" +
                                        "CPU: " + (root.cpuTemp !== "" ? root.cpuTemp : "N/A") + " · Boost: " + (root.boostEnabled ? "ON" : "OFF") + "\n" +
                                        "Fans: " + (root.cpuRpm !== "" ? root.cpuRpm : "0") + " RPM (" + root.fanModeLabel + ")\n" +
                                        "GPU: " + root.gpuMode + " (" + root.gpuPwr + ")" +
                                        (root.hasAnime ? "\nAniMe Matrix: " + root.animeMode + (root.animeAuto ? " [Auto]" : "") : "")

  function refresh() {
    if (stateProc.running) {
      root.refreshPending = true
      return
    }
    root.refreshPending = false
    stateProc.running = true
  }

  function toggle() {
    root.popupOpen = !root.popupOpen
    if (root.popupOpen) root.refresh()
  }

  function open() {
    root.popupOpen = true
    root.refresh()
  }

  function close() {
    root.popupOpen = false
  }

  function toggleBoost() {
    if (actionProc.running) return
    var target = root.boostEnabled ? "off" : "on"
    root.boostEnabled = !root.boostEnabled
    actionProc.command = ["bash", root.controllerPath, "set-boost", target]
    actionProc.running = true
  }

  function setFanCurve(mode) {
    if (actionProc.running) return
    root.fanMode = mode
    actionProc.command = ["bash", root.controllerPath, "set-fan-curve", mode, root.activeProfile]
    actionProc.running = true
  }

  function setProfile(name) {
    if (actionProc.running) return
    root.activeProfile = name
    actionProc.command = ["bash", root.controllerPath, "set-profile", name]
    actionProc.running = true
  }

  function setAnimeMode(mode) {
    if (actionProc.running) return
    root.animeMode = mode
    root.animeAuto = false
    actionProc.command = ["bash", root.controllerPath, "set-anime", mode]
    actionProc.running = true
  }

  function toggleAnimeAuto() {
    if (actionProc.running) return
    var nextVal = !root.animeAuto
    root.animeAuto = nextVal
    actionProc.command = ["bash", root.controllerPath, "set-anime-auto", nextVal ? "true" : "false"]
    actionProc.running = true
  }

  function switchGpuMode() {
    if (!root.bar) return
    root.close()
    root.bar.run("omarchy-launch-floating-terminal-with-presentation omarchy toggle hybrid gpu")
  }

  Timer {
    interval: root.popupOpen ? 3000 : 30000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Process {
    id: stateProc
    command: ["bash", root.controllerPath, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parts = String(text || "").trim().split("|")
        if (parts.length > 0 && parts[0] !== "") root.boostEnabled = (parts[0] === "1")
        if (parts.length > 1) root.cpuTemp = parts[1]
        if (parts.length > 2) root.gpuTemp = parts[2]
        if (parts.length > 3) root.cpuRpm = parts[3]
        if (parts.length > 4) root.gpuRpm = parts[4]
        if (parts.length > 5 && parts[5] !== "") root.fanMode = parts[5]
        if (parts.length > 6 && parts[6] !== "") root.activeProfile = parts[6]
        if (parts.length > 7 && parts[7] !== "") root.gpuMode = parts[7]
        if (parts.length > 8 && parts[8] !== "") root.gpuPwr = parts[8]
        if (parts.length > 9 && parts[9] !== "") root.animeMode = parts[9]
        if (parts.length > 10) root.animeAuto = (parts[10] === "true" || parts[10] === "1")
        if (parts.length > 11) root.hasAnime = (parts[11] === "true")
        if (parts.length > 12) root.hasAsusctl = (parts[12] === "true")
      }
    }
    onRunningChanged: {
      if (!running && root.refreshPending) root.refresh()
    }
  }

  Process {
    id: actionProc
    onExited: function(exitCode) {
      root.refresh()
    }
  }

  Component.onCompleted: root.refresh()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰈐 " + (root.boostEnabled ? "Boost" : "Eco") + (root.cpuTemp !== "" ? " " + root.cpuTemp : "")
    fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
    fontSize: Style.font.bodySmall
    horizontalMargin: 8
    active: root.popupOpen
    tooltipText: root.tooltipText
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.LeftButton) root.toggle()
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    onOpenChanged: {
      if (root.popupOpen !== open) root.popupOpen = open
    }
    contentWidth: popup.fittedContentWidth(Style.space(350))
    contentHeight: popup.fittedContentHeight(contentColumn.implicitHeight)

    Column {
      id: contentColumn
      anchors.fill: parent
      spacing: Style.space(10)

      // Header with Title and Profile Badge
      Row {
        width: parent.width
        spacing: Style.space(8)

        Text {
          text: "󰈐 ROG Control Center"
          color: root.popupForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
        }

        Item {
          width: Math.max(0, parent.width - parent.children[0].implicitWidth - profileBadge.implicitWidth - Style.space(8))
          height: 1
        }

        BorderSurface {
          id: profileBadge
          anchors.verticalCenter: parent.verticalCenter
          implicitWidth: badgeText.implicitWidth + Style.space(12)
          implicitHeight: badgeText.implicitHeight + Style.space(6)
          color: Style.normalFillFor(root.popupForeground, Color.accent)
          borderSpec: Border.controlSpec("normal", root.popupForeground, Color.accent)
          radius: Style.cornerRadius

          Text {
            id: badgeText
            anchors.centerIn: parent
            text: root.activeProfile.toUpperCase()
            color: root.popupForeground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.0
          }
        }
      }

      // Live Telemetry Cards
      Row {
        width: parent.width
        spacing: Style.space(8)

        BorderSurface {
          width: (parent.width - Style.space(16)) / 3
          implicitHeight: Style.space(42)
          color: Style.normalFillFor(root.popupForeground, Color.accent)
          borderSpec: Border.controlSpec("normal", root.popupForeground, Color.accent)
          radius: Style.cornerRadius

          Column {
            anchors.centerIn: parent
            spacing: Style.space(1)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "CPU"
              color: root.dimForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.cpuTemp !== "" ? root.cpuTemp : "N/A"
              color: root.popupForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }
        }

        BorderSurface {
          width: (parent.width - Style.space(16)) / 3
          implicitHeight: Style.space(42)
          color: Style.normalFillFor(root.popupForeground, Color.accent)
          borderSpec: Border.controlSpec("normal", root.popupForeground, Color.accent)
          radius: Style.cornerRadius

          Column {
            anchors.centerIn: parent
            spacing: Style.space(1)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "GPU"
              color: root.dimForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.gpuTemp !== "" ? root.gpuTemp : "N/A"
              color: root.popupForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }
        }

        BorderSurface {
          width: (parent.width - Style.space(16)) / 3
          implicitHeight: Style.space(42)
          color: Style.normalFillFor(root.popupForeground, Color.accent)
          borderSpec: Border.controlSpec("normal", root.popupForeground, Color.accent)
          radius: Style.cornerRadius

          Column {
            anchors.centerIn: parent
            spacing: Style.space(1)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "FAN SPEED"
              color: root.dimForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.cpuRpm !== "" && root.cpuRpm !== "0" ? root.cpuRpm + " RPM" : "Silent"
              color: root.popupForeground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }
        }
      }

      PanelSeparator { foreground: root.popupForeground }

      // 1. Power Profile Section
      PanelSectionHeader {
        text: "POWER PROFILE"
        foreground: root.popupForeground
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        Button {
          width: (parent.width - Style.space(12)) / 3
          text: "󰌶 Quiet"
          bordered: true
          selected: root.activeProfile === "Quiet"
          foreground: root.popupForeground
          onClicked: root.setProfile("Quiet")
        }

        Button {
          width: (parent.width - Style.space(12)) / 3
          text: "󰾅 Balanced"
          bordered: true
          selected: root.activeProfile === "Balanced"
          foreground: root.popupForeground
          onClicked: root.setProfile("Balanced")
        }

        Button {
          width: (parent.width - Style.space(12)) / 3
          text: "󱐋 Perf"
          bordered: true
          selected: root.activeProfile === "Performance"
          foreground: root.popupForeground
          onClicked: root.setProfile("Performance")
        }
      }

      PanelSeparator { foreground: root.popupForeground }

      // 2. CPU Boost Section
      Row {
        width: parent.width
        PanelSectionHeader {
          text: "CPU PERFORMANCE"
          foreground: root.popupForeground
          anchors.verticalCenter: parent.verticalCenter
        }
        Item {
          width: Math.max(0, parent.width - parent.children[0].implicitWidth - boostStatusText.implicitWidth)
          height: 1
        }
        Text {
          id: boostStatusText
          anchors.verticalCenter: parent.verticalCenter
          text: root.boostEnabled ? "Active (Max Clocks)" : "Eco (Base Clocks)"
          color: root.boostEnabled ? Style.selectedStateColor(root.popupForeground, Color.accent) : root.dimForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Button {
        width: parent.width
        text: root.boostEnabled ? "󰓅 Disable Boost (Cool & Quiet Eco)" : "󰓅 Enable Boost (Max Turbo Clocks)"
        leftAlign: true
        bordered: true
        selected: root.boostEnabled
        foreground: root.popupForeground
        tooltipText: "When disabled, CPU temperatures drop by 15-25°C with base clock speeds."
        onClicked: root.toggleBoost()
      }

      PanelSeparator { foreground: root.popupForeground }

      // 3. Cooling & Fan Curves
      Row {
        width: parent.width
        PanelSectionHeader {
          text: "COOLING FAN CURVE"
          foreground: root.popupForeground
          anchors.verticalCenter: parent.verticalCenter
        }
        Item {
          width: Math.max(0, parent.width - parent.children[0].implicitWidth - fanStatusText.implicitWidth)
          height: 1
        }
        Text {
          id: fanStatusText
          anchors.verticalCenter: parent.verticalCenter
          text: root.fanModeLabel
          color: root.popupForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        Button {
          width: (parent.width - Style.space(6)) / 2
          text: "󰈐 Aggressive"
          bordered: true
          selected: root.fanMode === "cool"
          foreground: root.popupForeground
          tooltipText: "Constant gentle airflow (25%) at idle to eliminate heat buildup, aggressive ramp under load."
          onClicked: root.setFanCurve("cool")
        }

        Button {
          width: (parent.width - Style.space(6)) / 2
          text: "󰂛 Silent"
          bordered: true
          selected: root.fanMode === "silent"
          foreground: root.popupForeground
          tooltipText: "0 RPM dead-silent idle up to 55°C, starting above motor stall speed (20%) at 60°C."
          onClicked: root.setFanCurve("silent")
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        Button {
          width: (parent.width - Style.space(6)) / 2
          text: "󱐋 Turbo 100%"
          bordered: true
          selected: root.fanMode === "turbo"
          foreground: root.popupForeground
          tooltipText: "Forces maximum fan speed for heavy gaming or intensive compiles."
          onClicked: root.setFanCurve("turbo")
        }

        Button {
          width: (parent.width - Style.space(6)) / 2
          text: "󰁯 Factory"
          bordered: true
          selected: root.fanMode === "default"
          foreground: root.popupForeground
          tooltipText: "Reset fan curves to ASUS default firmware profiles with hardware hysteresis."
          onClicked: root.setFanCurve("default")
        }
      }

      PanelSeparator { foreground: root.popupForeground }

      // 4. GPU Mode Section
      Row {
        width: parent.width
        PanelSectionHeader {
          text: "GPU MODE"
          foreground: root.popupForeground
          anchors.verticalCenter: parent.verticalCenter
        }
        Item {
          width: Math.max(0, parent.width - parent.children[0].implicitWidth - gpuStatusText.implicitWidth)
          height: 1
        }
        Text {
          id: gpuStatusText
          anchors.verticalCenter: parent.verticalCenter
          text: root.gpuMode + " (" + root.gpuPwr + ")"
          color: root.gpuPwr === "active" ? Style.selectedStateColor(root.popupForeground, Color.accent) : root.dimForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Button {
        width: parent.width
        text: root.gpuMode === "Integrated" ? "󰢮 Switch to Hybrid Mode (dGPU On)" : "󰢮 Switch to Integrated Mode (Save Power)"
        leftAlign: true
        bordered: true
        foreground: root.popupForeground
        tooltipText: "Open Omarchy's GPU mode switcher"
        onClicked: root.switchGpuMode()
      }

      PanelSeparator {
        foreground: root.popupForeground
        visible: root.hasAnime
      }

      // 5. AniMe Matrix (only visible on laptops with AniMe Matrix hardware)
      Row {
        width: parent.width
        visible: root.hasAnime
        PanelSectionHeader {
          text: "ANIME MATRIX LID"
          foreground: root.popupForeground
          anchors.verticalCenter: parent.verticalCenter
        }
        Item {
          width: Math.max(0, parent.width - parent.children[0].implicitWidth - animeStatusText.implicitWidth)
          height: 1
        }
        Text {
          id: animeStatusText
          anchors.verticalCenter: parent.verticalCenter
          text: root.animeMode.toUpperCase() + (root.animeAuto ? " (AUTO)" : "")
          color: root.animeMode !== "off" ? Style.selectedStateColor(root.popupForeground, Color.accent) : root.dimForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Toggle {
        width: parent.width
        visible: root.hasAnime
        label: "Auto Battery Optimization"
        description: "Off on battery, animated/static on AC power."
        checked: root.animeAuto
        foreground: root.popupForeground
        titleSize: Style.font.bodySmall
        descriptionSize: Style.font.caption
        onClicked: root.toggleAnimeAuto()
      }

      Row {
        width: parent.width
        visible: root.hasAnime
        spacing: Style.space(6)

        Button {
          width: (parent.width - Style.space(12)) / 3
          text: "󰌵 Off"
          bordered: true
          selected: root.animeMode === "off"
          foreground: root.popupForeground
          onClicked: root.setAnimeMode("off")
        }

        Button {
          width: (parent.width - Style.space(12)) / 3
          text: "󰌶 Static"
          bordered: true
          selected: root.animeMode === "static"
          foreground: root.popupForeground
          onClicked: root.setAnimeMode("static")
        }

        Button {
          width: (parent.width - Style.space(12)) / 3
          text: "󰑋 Animated"
          bordered: true
          selected: root.animeMode === "animated"
          foreground: root.popupForeground
          onClicked: root.setAnimeMode("animated")
        }
      }
    }
  }
}
