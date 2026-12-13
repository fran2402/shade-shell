import QtQuick
import QtQuick.Layouts
import Quickshell

// Sun & moon (desk widget, from the weather): today's rise and set, the daylight, and the moon's
// phase, how much is lit, its rise and set. Given the height each gets its arc across the sky
// (SkyArc), side by side when wide, one above the other when narrow.
UiCard {
    id: c
    required property var desk
    Layout.preferredWidth: 340
    spacing: 10

    readonly property var w: desk.weather || ({})
    function mins(t) { const m = /^(\d+):(\d+)$/.exec(t || ""); return m ? +m[1] * 60 + +m[2] : -1; }
    readonly property int nowMin: desk.now.getHours() * 60 + desk.now.getMinutes()
    // 0..1 along a rise → set pass (set after midnight wraps), -1 when it isn't up
    function along(rise, set) {
        const r = mins(rise), s0 = mins(set);
        if (r < 0 || s0 < 0) return -1;
        const s = s0 > r ? s0 : s0 + 1440, n = nowMin >= r ? nowMin : nowMin + 1440;
        return n <= s ? (n - r) / (s - r) : -1;
    }
    readonly property int dayLen: {
        const r = mins(w.sunrise), s = mins(w.sunset);
        return r >= 0 && s > r ? s - r : 0;
    }
    readonly property bool wide: width >= 420
    readonly property real arcH: limit <= 0 ? 56 : Math.min(90, wide ? room - 70 : (room - 2 * 62 - 2 * spacing) / 2)
    readonly property bool showArcs: limit <= 0 || arcH >= 36

    component Body: ColumnLayout {
        id: b
        property string kind
        property string head
        property string big
        property string note
        property string rise
        property string set
        property real frac: -1
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 4
        GText { text: b.head.toUpperCase(); color: b.kind === "moon" ? Pal.secondary : Pal.primary; font.pixelSize: Glass.fs(11); font.weight: Font.ExtraBold; font.letterSpacing: 1.6 }
        SkyArc {
            visible: c.showArcs
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(36, c.arcH)
            kind: b.kind; frac: b.frac; phase: c.w.moonPhase || 0
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            GText { text: b.big; color: Glass.textPrimary; font.pixelSize: Glass.fs(14); font.weight: Font.Bold }
            GText { Layout.fillWidth: true; text: b.note; color: Glass.textMuted; font.pixelSize: Glass.fs(11); elide: Text.ElideRight }
        }
        RowLayout {
            spacing: 12
            Row { spacing: 4; Ph { icon: Glass.ic.arrowUp; size: 11; color: Glass.textFaint; weight: "bold"; anchors.verticalCenter: parent.verticalCenter }
                  GText { text: b.rise || "–"; color: Glass.textBody; font.pixelSize: Glass.fs(12) } }
            Row { spacing: 4; Ph { icon: Glass.ic.arrowDown; size: 11; color: Glass.textFaint; weight: "bold"; anchors.verticalCenter: parent.verticalCenter }
                  GText { text: b.set || "–"; color: Glass.textBody; font.pixelSize: Glass.fs(12) } }
        }
    }

    UiNote { visible: !c.w.sunrise; text: c.w.error ? "No weather (offline)" : "…" }
    GridLayout {
        visible: !!c.w.sunrise
        Layout.fillWidth: true
        columns: c.wide ? 2 : 1
        columnSpacing: 24
        rowSpacing: 12
        Body {
            kind: "sun"; head: "Sun"
            big: Math.floor(c.dayLen / 60) + " h " + c.dayLen % 60 + " min"; note: "of daylight"
            rise: c.w.sunrise || ""; set: c.w.sunset || ""
            frac: c.along(c.w.sunrise, c.w.sunset)
        }
        Body {
            kind: "moon"; head: "Moon"
            big: (c.w.moonLit !== undefined ? c.w.moonLit : "–") + "% lit"; note: (c.w.moonName || "").toLowerCase()
            rise: c.w.moonrise || ""; set: c.w.moonset || ""
            frac: c.along(c.w.moonrise, c.w.moonset)
        }
    }
    Item { Layout.fillHeight: true }
}
