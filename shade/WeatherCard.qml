import QtQuick
import QtQuick.Layouts
import "curve.js" as Curve

// Weather widget (Desk.qml), stacked: now; the next 12 hours' temperature (15-minute steps);
// the next days with their ranges; rain in the next hour as a graph, with UV, pressure, air
// quality, wind and precipitation beside it.
//   w: output of scripts/weather.py    rain: output of scripts/rain.py
UiCard {
    id: card
    property var w: ({})
    property var rain: ({})
    property bool relocatable: false        // the desk: a button looks the location up again
    property bool relocating: false
    signal relocate()

    // resized (UiCard.limit): sections by priority — now, the next days, the 12-hour graph, rain and
    // conditions — while they fit; the conditions column needs the width
    readonly property real gapH: 2 * 9 + 1                 // spacing around a divider
    readonly property bool showDays: room >= nowRow.implicitHeight + gapH + daysCol.implicitHeight
    readonly property bool showGraph: showDays && room >= nowRow.implicitHeight + 2 * gapH + daysCol.implicitHeight + hours.implicitHeight
    readonly property bool showRain: showGraph && room >= nowRow.implicitHeight + 3 * gapH + daysCol.implicitHeight + hours.implicitHeight + rainRow.implicitHeight
    readonly property bool showConditions: width >= 330

    Layout.preferredWidth: 372

    function wIcon(code) {
        return code ? Glass.ic["w" + code[0].toUpperCase() + code.slice(1)] || Glass.ic.wCloud : "";
    }
    readonly property bool ready: w.temp !== undefined
    readonly property var steps: w.steps || []
    readonly property var days: w.days || []
    readonly property real weekLo: days.length ? Math.min(...days.map(d => card.loX(d))) : 0
    readonly property real weekHi: days.length ? Math.max(...days.map(d => card.hiX(d))) : 1
    // the range bars use the unrounded temperatures (weather.py hiX / loX); the labels stay rounded
    function loX(d) { return d.loX ?? d.lo; }
    function hiX(d) { return d.hiX ?? d.hi; }
    UiNote { visible: !!card.w.error; text: "Weather: " + (card.w.error || ""); color: Glass.red }
    UiNote { visible: !card.ready && !card.w.error; text: "Loading the weather…" }

    ColumnLayout {
        visible: card.ready
        Layout.fillWidth: true
        spacing: 9

        // ---- now: place and temperature left, conditions right
        RowLayout {
            id: nowRow
            Layout.fillWidth: true
            ColumnLayout {
                spacing: 0
                RowLayout {
                    spacing: 6
                    GText { font.weight: Font.Bold; text: card.relocating ? "locating…" : card.w.place || ""; color: Glass.textPrimary }
                    Ph { weight: "bold"; icon: Glass.ic.here; color: Glass.textPrimary; size: 11}
                    DeskIcon {
                        visible: card.relocatable && !card.relocating
                        icon: Glass.ic.refresh
                        tip: "Find my location again"
                        onClicked: card.relocate()
                    }
                }
                GText { text: card.w.temp + "°"; color: Glass.textPrimary; font.pixelSize: Glass.fs(34); font.weight: Font.ExtraBold }
            }
            Item { Layout.fillWidth: true }
            ColumnLayout {
                spacing: 2
                Ph { weight: "bold"; Layout.alignment: Qt.AlignRight; icon: card.wIcon(card.w.code); color: Pal.primary; size: 24}
                GText { Layout.alignment: Qt.AlignRight; text: card.w.word || "" }
                GText { Layout.alignment: Qt.AlignRight; text: "H:" + card.w.hi + "°  L:" + card.w.lo + "°"; color: Glass.textMuted }
            }
        }

        Rectangle { visible: card.showGraph; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Glass.divider }

        // ---- next 12 hours' temperature
        MetricGraph {
            id: hours
            visible: card.showGraph
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            values: card.steps.map(s => s.temp)
            labels: Curve.hourTicks(card.steps.map(s => s.time))
            times: card.steps.map(s => s.time)
            unit: "°"
            warmth: true
            marks: Curve.skyMarks(card.w.marks, Glass.ic, Pal.primary, Glass.textBody)
        }

        Rectangle { visible: card.showDays; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Glass.divider }

        // ---- next days
        ColumnLayout {
            id: daysCol
            visible: card.showDays
            Layout.fillWidth: true
            spacing: 3
            Repeater {
                model: card.days
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    GText { text: modelData.day; Layout.preferredWidth: 32 }
                    Ph { weight: "bold"; icon: card.wIcon(modelData.code); size: 15; Layout.preferredWidth: 18 }
                    GText { text: modelData.lo + "°"; color: Glass.textMuted; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 30 }
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        Rectangle { anchors.fill: parent; radius: Glass.rControl; color: Glass.ctrl }
                        Rectangle {
                            readonly property real span: Math.max(1, card.weekHi - card.weekLo)
                            x: parent.width * (card.loX(modelData) - card.weekLo) / span
                            width: Math.max(4, parent.width * (card.hiX(modelData) - card.loX(modelData)) / span)
                            height: parent.height
                            radius: Glass.rControl
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                // low → high in the temperature graph's colours (Curve.tempColor), sampled
                                // at five points so a wide range passes through its hues
                                GradientStop { position: 0; color: Curve.tempColor(card.loX(modelData)) }
                                GradientStop { position: 0.25; color: Curve.tempColor(card.loX(modelData) + (card.hiX(modelData) - card.loX(modelData)) * 0.25) }
                                GradientStop { position: 0.5; color: Curve.tempColor(card.loX(modelData) + (card.hiX(modelData) - card.loX(modelData)) * 0.5) }
                                GradientStop { position: 0.75; color: Curve.tempColor(card.loX(modelData) + (card.hiX(modelData) - card.loX(modelData)) * 0.75) }
                                GradientStop { position: 1; color: Curve.tempColor(card.hiX(modelData)) }
                            }
                        }
                    }
                    GText { text: modelData.hi + "°"; Layout.preferredWidth: 30 }
                }
            }
        }

        Rectangle { visible: card.showRain; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Glass.divider }

        // ---- rain in the next hour (5-minute steps) and the conditions beside it
        RowLayout {
            id: rainRow
            visible: card.showRain
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 2
                // the first hour of rain.py's 2 (now, +5 min, … +60 min)
                readonly property var mmh: (card.rain.mmh || []).slice(0, 13)
                GText { text: "Rain · next hour (mm/h)"; color: Pal.tertiary; font.pixelSize: Glass.fs(11) }
                UiNote { visible: parent.mmh.length < 2; text: card.rain.error ? "Rain: " + card.rain.error : "Loading the rain…" }
                MetricGraph {
                    visible: parent.mmh.length > 1
                    Layout.fillWidth: true
                    Layout.preferredHeight: 104
                    values: parent.mmh
                    labels: parent.mmh.map((_, i) => i === 0 ? "now" : i % 3 === 0 ? "+" + i * 5 : "")
                    times: parent.mmh.map((_, i) => i === 0 ? "Now" : "+" + i * 5 + " min")
                    unit: " mm/h"
                    floor: 0
                    ceil: 1
                    tint: Pal.tertiary
                }
            }

            Rectangle { visible: card.showConditions; Layout.preferredWidth: 1; Layout.fillHeight: true; color: Glass.divider }

            // conditions now
            ColumnLayout {
                visible: card.showConditions
                Layout.preferredWidth: 120
                Layout.maximumWidth: 120
                Layout.alignment: Qt.AlignTop
                spacing: 7
                Repeater {
                    // [icon, what (for reading the code), value, tint]
                    model: [
                        [Glass.ic.uv, "UV index", card.w.uv !== undefined ? card.w.uv + " " + card.w.uvWord : "–", Pal.primary],
                        [Glass.ic.perf, "Pressure", card.w.pressure ? card.w.pressure + " hPa" : "–", Pal.primary],
                        [Glass.ic.leaf, "Air quality", card.w.aqi !== undefined ? card.w.aqi + " " + card.w.aqiWord : "–", Pal.primary],
                        [Glass.ic.wind, "Wind", card.w.wind !== undefined ? card.w.wind + " km/h " + card.w.windDir : "–", Pal.primary],
                        [Glass.ic.umbrella, "Precipitation", card.w.precip !== undefined ? card.w.precip + " mm today" : "–", Pal.primary]
                    ]
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        Ph { weight: "bold"; icon: modelData[0]; color: modelData[3]; size: 14; Layout.preferredWidth: 16 }
                        GText { text: modelData[2]; color: Glass.textBody; font.pixelSize: Glass.fs(12) }
                    }
                }
            }
        }
    }
    Item { Layout.fillHeight: true }       // resized taller than the content: the rest stays at the bottom
}
