import QtQuick
import QtQuick.Layouts

// Word of the day on the idle screen (Idle.qml), under what's playing: English Wiktionary's
// Foreign Word of the Day (scripts/wotd.py) — the word, language · part of speech, meaning
// and etymology.
//   w: wotd.py output
IdleCard {
    id: c
    property var w: ({})
    Layout.preferredWidth: 380
    spacing: 6

    IdleHead { title: "word of the day"; dot: Glass.magenta; note: "wiktionary" }
    GText { font.weight: Font.DemiBold; visible: !c.w.word; text: c.w.error ? "offline" : "…"; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }

    ColumnLayout {
        visible: !!c.w.word
        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.topMargin: 4
            spacing: 10
            GText {
                text: "”"
                color: Pal.primary
                font.family: Glass.fontDisplay
                font.pixelSize: Glass.fs(48)
                renderType: Text.QtRendering
                Layout.preferredHeight: 34              // the glyph sits high in its line box
                verticalAlignment: Text.AlignTop
                Layout.alignment: Qt.AlignTop
            }
            GText { font.weight: Font.Bold;
                Layout.fillWidth: true
                text: c.w.word || ""
                color: Glass.textPrimary
                font.family: Glass.fontDisplay
                font.pixelSize: Glass.fs(30)
                renderType: Text.QtRendering
                elide: Text.ElideRight
            }
        }
        GText {
            text: [c.w.lang, c.w.pos].filter(s => s).join(" · ").toLowerCase()
            color: Glass.textMuted
            font.pixelSize: Glass.fs(11)
        }
        Repeater {
            model: c.w.defs || []
            GText {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                text: ((c.w.defs || []).length > 1 ? (index + 1) + ". " : "") + modelData
                color: Glass.textBody
                font.pixelSize: Glass.fs(12)
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
        Rectangle { visible: !!c.w.etym; Layout.fillWidth: true; Layout.topMargin: 4; implicitHeight: 1; color: Glass.divider; opacity: 0.5 }
        GText {
            visible: !!c.w.etym
            Layout.fillWidth: true
            text: c.w.etym || ""
            color: Glass.textMuted
            font.pixelSize: Glass.fs(11)
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }
}
