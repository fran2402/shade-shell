import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Word of the day (desk widget): English Wiktionary's Foreign Word of the Day (scripts/wotd.py,
// cached per day) — the word, language · part of speech, then as many meanings and as much of the
// etymology as fit. Click opens the entry.
UiCard {
    id: c
    Layout.preferredWidth: 340
    spacing: 6
    clickable: !!w.url
    onClicked: Quickshell.execDetached(["xdg-open", w.url])

    property var w: ({})
    Process {
        id: fetch
        command: ["python3", Quickshell.shellDir + "/scripts/wotd.py"]
        stdout: StdioCollector { onStreamFinished: { try { c.w = JSON.parse(text); } catch (e) {} } }
    }
    // the script caches the day's word: asking hourly is cheap, and a new day shows soon after midnight
    Timer { interval: 3600000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!fetch.running) fetch.running = true }

    readonly property bool tall: limit <= 0 || room >= 150
    readonly property int defLines: limit <= 0 ? 2 : Math.max(1, Math.floor((room - 90) / 18 / Math.max(1, (w.defs || []).length)))

    UiTitle { icon: Glass.ic.quotes; title: "Word of the day"; tint: Glass.magenta; context: "wiktionary" }
    UiNote { visible: !c.w.word; text: c.w.error ? "offline" : "…" }
    GText {
        visible: !!c.w.word
        Layout.fillWidth: true
        text: c.w.word || ""
        color: Glass.textPrimary
        font.family: Glass.fontDisplay
        font.pixelSize: Glass.fs(Math.max(20, Math.min(40, c.width / 10)))
        font.weight: Font.Bold
        renderType: Text.QtRendering
        elide: Text.ElideRight
    }
    GText {
        visible: !!c.w.word
        text: [c.w.lang, c.w.pos].filter(s => s).join(" · ").toLowerCase()
        color: Glass.textMuted
        font.pixelSize: Glass.fs(11)
    }
    Repeater {
        model: c.tall ? (c.w.defs || []) : (c.w.defs || []).slice(0, 1)
        GText {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            text: ((c.w.defs || []).length > 1 ? (index + 1) + ". " : "") + modelData
            color: Glass.textBody
            font.pixelSize: Glass.fs(12)
            wrapMode: Text.Wrap
            maximumLineCount: c.defLines
            elide: Text.ElideRight
        }
    }
    // the etymology takes what's left
    GText {
        id: etym
        visible: !!c.w.etym && (c.limit <= 0 || c.room >= 170)
        Layout.fillWidth: true
        Layout.topMargin: 4
        text: c.w.etym || ""
        color: Glass.textMuted
        font.pixelSize: Glass.fs(11)
        wrapMode: Text.Wrap
        maximumLineCount: c.limit <= 0 ? 3 : Math.max(1, Math.floor((c.limit - 2 * c.pad - y - 4) / 16))
        elide: Text.ElideRight
    }
    Item { Layout.fillHeight: true }
}
