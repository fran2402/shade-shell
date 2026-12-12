import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Live catalogue of the design system: every token and building block, drawn by the real
// components. Open it while building something new and copy from it (DESIGN.md has the code).
//   qs -c shade ipc call gallery toggle
Scope {
    id: gal
    required property var shell
    property bool open: false
    property bool demoOn: true
    property real demoLevel: 0.6
    property int demoStep: 4

    IpcHandler {
        target: "gallery"
        function toggle(): void { gal.open = !gal.open; }
        function hide(): void { gal.open = false; }
    }

    GlassWindow {
        open: gal.open
        namespace: "shade-gallery"
        panelWidth: 860
        panelHeight: 700
        screen: gal.shell.focusedScreen()
        onDismissed: gal.open = false

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 2
            contentHeight: col.implicitHeight + 2 * Glass.padY
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            focus: true
            Keys.onEscapePressed: gal.open = false

            ColumnLayout {
                id: col
                x: Glass.padX
                y: Glass.padY
                width: flick.width - 2 * Glass.padX
                spacing: Glass.s4

                UiTitle {
                    icon: Glass.ic.palette; title: "Gallery"; context: "shade design system · DESIGN.md"
                    UiIconButton { size: 24; icon: Glass.ic.x; tip: "Close"; onClicked: gal.open = false }
                }

                // ---- colour ----
                UiSection { icon: Glass.ic.palette; label: "Colour"; note: "Glass.* · Pal.* (wallpaper)" }
                Flow {
                    Layout.fillWidth: true
                    spacing: Glass.s2
                    Repeater {
                        model: [["Pal.primary", Pal.primary], ["Pal.secondary", Pal.secondary], ["Pal.tertiary", Pal.tertiary],
                                ["red", Glass.red], ["green", Glass.green], ["yellow", Glass.yellow], ["orange", Glass.orange],
                                ["cyan", Glass.cyan], ["magenta", Glass.magenta], ["blue", Glass.blue],
                                ["textPrimary", Glass.textPrimary], ["textBody", Glass.textBody], ["textMuted", Glass.textMuted],
                                ["textFaint", Glass.textFaint], ["tick", Glass.tick], ["ctrl", Glass.ctrl], ["divider", Glass.divider],
                                ["well / rowBg", Glass.well], ["hoverBg", Glass.hoverBg], ["selBg", Glass.selBg]]
                        Column {
                            required property var modelData
                            spacing: 3
                            Rectangle { width: 70; height: 26; radius: Glass.rChip; color: modelData[1]; border.width: 1; border.color: Glass.ctrl }
                            GText { text: modelData[0]; color: Glass.textFaint; font.pixelSize: Glass.fsMicro }
                        }
                    }
                }

                // ---- type ----
                UiSection { icon: Glass.ic.textT; label: "Type"; note: "GText · Maple Mono · Glass.fs*" }
                UiWell {
                    spacing: 2
                    Repeater {
                        model: [["fsDisplay", Glass.fsDisplay, Font.Bold], ["fsTitle", Glass.fsTitle, Font.Bold], ["fsLarge", Glass.fsLarge, Font.DemiBold],
                                ["fsBody (default)", Glass.fsBody, Font.DemiBold], ["fsSmall", Glass.fsSmall, Font.DemiBold],
                                ["fsCaption", Glass.fsCaption, Font.DemiBold], ["fsMicro", Glass.fsMicro, Font.DemiBold]]
                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            GText { Layout.preferredWidth: 140; text: modelData[0] + " · " + modelData[1]; color: Glass.textFaint; font.pixelSize: Glass.fsCaption }
                            GText { text: "The quick brown fox · 13:59"; color: Glass.textPrimary; font.pixelSize: modelData[1]; font.weight: modelData[2] }
                        }
                    }
                    RowLayout {
                        spacing: Glass.s4
                        // the three weights (Glass.wBody / wStrong / wHeavy), in the chosen font
                        GText { text: "SemiBold · body" }
                        GText { text: "Bold · strong"; font.weight: Glass.wStrong }
                        GText { text: "ExtraBold · heavy"; font.weight: Glass.wHeavy }
                    }
                }

                // ---- icons ----
                UiSection { icon: Glass.ic.shapes; label: "Icons"; note: "Ph { icon: Glass.ic.name; weight }" }
                RowLayout {
                    spacing: Glass.s4
                    Repeater {
                        model: ["regular", "bold", "fill", "duotone", "light", "thin"]
                        Column {
                            required property string modelData
                            spacing: 4
                            Ph { anchors.horizontalCenter: parent.horizontalCenter; icon: Glass.ic.bell; weight: modelData; exact: true; size: 22; color: Glass.textPrimary }
                            GText { text: modelData; color: Glass.textFaint; font.pixelSize: Glass.fsCaption }
                        }
                    }
                }

                // ---- controls ----
                UiSection { icon: Glass.ic.sliders; label: "Controls" }
                Flow {
                    Layout.fillWidth: true
                    spacing: Glass.s2
                    UiButton { text: "default" }
                    UiButton { text: "primary"; kind: "primary"; icon: Glass.ic.check }
                    UiButton { text: "ok"; kind: "ok" }
                    UiButton { text: "danger"; kind: "danger" }
                    UiButton { text: "forget"; kind: "forget" }
                    UiButton { text: "ghost"; kind: "ghost" }
                    UiButton { text: "size 36"; size: 36 }
                    UiIconButton { icon: Glass.ic.gear; tip: "icon button" }
                    UiIconButton { icon: Glass.ic.moon; on: true; tip: "on" }
                    UiIconButton { icon: Glass.ic.power; tint: Glass.red; tip: "tinted" }
                    UiToggle { on: gal.demoOn; onToggled: gal.demoOn = !gal.demoOn }
                    UiBadge { text: "solid" }
                    UiBadge { text: "soft"; solid: false; tint: Pal.primary }
                }
                UiSlider { icon: Glass.ic.speaker; value: gal.demoLevel; onMoved: v => gal.demoLevel = v }
                UiSlider { icon: Glass.ic.sun; value: 1 - gal.demoLevel; onMoved: v => gal.demoLevel = 1 - v }
                UiSlider { icon: Glass.ic.speaker; value: 0; onMoved: v => {} }          // at 0: the grey icon square
                UiSlider { steps: 10; value: gal.demoStep / 9; readout: (gal.demoStep + 1) + " px"; onMoved: v => gal.demoStep = Math.round(v * 9) }
                UiSeg { value: gal.demoLevel; count: 20 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Glass.s2
                    UiTile { icon: Glass.ic.wifi; label: "UiTile"; sub: "on"; on: true }
                    UiTile { icon: Glass.ic.bluetooth; label: "UiTile"; sub: "off" }
                    UiTile { icon: Glass.ic.moon; label: "centered"; sub: "sub"; centered: true }
                    UiTile { icon: Glass.ic.gauge; label: "unavailable"; available: false }
                }
                UiField { icon: Glass.ic.search; placeholder: "UiField · icon, placeholder, secret, input.onAccepted" }

                // ---- structure ----
                UiSection { icon: Glass.ic.layout; label: "Structure"; note: "UiTitle · UiSection · UiWell · UiRow · UiKv · UiHair" }
                UiWell {
                    UiTitle { icon: Glass.ic.battery; title: "UiTitle"; context: "context line"; UiBadge { text: "status" } }
                    UiHair {}
                    UiRow { GText { text: "UiRow (hover me)"; Layout.fillWidth: true } GText { text: "value"; color: Glass.textFaint } }
                    UiRow { selected: true; GText { text: "UiRow · selected"; Layout.fillWidth: true } }
                    UiKv { key: "UiKv"; value: "42 %" }
                    Row { spacing: Glass.s4; UiLegend { text: "UiLegend" } UiLegend { text: "secondary"; swatch: Pal.secondary } }
                    UiNote { text: "UiNote: a quiet wrapped line for loading states, errors and hints." }
                    UiEmpty { icon: Glass.ic.bellOff; text: "UiEmpty"; sub: "empty state" }
                    Keycaps { Layout.fillWidth: true; hints: [[["↑", "↓"], "select"], [["↵"], "open"], [["esc"], "close"]]; status: "Keycaps footer" }
                }

                // ---- surfaces ----
                UiSection { icon: Glass.ic.stack; label: "Surfaces"; note: "EdgePopup · GlassWindow · PopWindow · UiPanel · UiCard" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Glass.s3
                    UiCard {
                        Layout.preferredWidth: 380
                        UiTitle { icon: Glass.ic.sun; title: "UiCard"; context: "desk / idle card" }
                        UiNote { text: "A UiPanel with a padded column. Popups grow out of the frame: EdgePopup, via GlassWindow (utilities, bottom edge) or PopWindow (bar popovers). This gallery is one." }
                    }
                    UiChecker { Layout.preferredWidth: 80; Layout.preferredHeight: 80; cell: 8 }
                }
            }
        }
    }
}
