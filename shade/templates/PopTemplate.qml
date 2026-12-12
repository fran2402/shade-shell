import QtQuick
import QtQuick.Layouts

// TEMPLATE — a bar popover panel (like PopSound / PopBattery).
// 1. Copy to shade/PopThing.qml.
// 2. Add a window for it in Popovers.qml, next to the others:
//      PopWindow {
//          pop: eng
//          name: "thing"
//          aTop: true
//          mx: Math.max(8, Math.round(eng.screenW - eng.anchorAlong - implicitWidth / 2))
//          content: Component { PopThing { pop: eng } }
//      }
// 3. Open it from waybar: qs -c shade ipc call pop toggle thing
// Anatomy (design v2): UiTitle → one UiWell hero → UiHair-split sections → rows.
ColumnLayout {
    id: thing
    required property var pop
    readonly property bool active: pop.current === "thing"   // refresh data only while shown

    width: 300
    spacing: Glass.s3

    // optional: return true for keys you handle (Esc already closes)
    function key(k) { return false; }

    UiTitle {
        icon: Glass.ic.pulse; title: "Thing"; context: "source"
        GText { text: "42%"; color: Pal.primary; font.weight: Font.Bold }
    }

    UiWell {
        GText { text: "42"; color: Glass.textPrimary; font.pixelSize: Glass.fsDisplay; font.weight: Font.Medium }
        UiSeg { value: 0.42 }
    }

    UiHair {}
    UiSection { icon: Glass.ic.sliders; label: "Settings" }
    UiRow {
        GText { text: "Enabled"; Layout.fillWidth: true }
        UiToggle { on: true }
    }
    UiKv { key: "status"; value: "ok" }
}
