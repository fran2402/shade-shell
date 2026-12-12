import QtQuick
import QtQuick.Layouts
import Quickshell

// GitHub widget (Desk.qml): your 4 most recently committed local repos with branch and state,
// and the last 26 weeks of contributions as a heatmap with total and streak.
// Click opens the GitHub profile.
//   gh: output of scripts/github.py
UiCard {
    id: card
    property var gh: ({})
    Layout.preferredWidth: 356            // two squares and the gap between them
    clickable: !!gh.user
    onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/" + gh.user])

    readonly property var dots: [Glass.orange, Glass.cyan, Glass.blue, Glass.red, Glass.magenta, Glass.green]
    function dot(name) {
        let h = 0;
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) >>> 0;
        return dots[h % dots.length];
    }
    // the repo's state as coloured pieces: "3 mod", "untracked 7", ↑2, ↓4 behind, or clean
    function parts(r) {
        const out = [];
        if (r.mod) out.push({ text: r.mod + " mod", color: Glass.yellow });
        if (r.untracked) out.push({ text: "untracked " + r.untracked, color: Glass.red });
        if (r.ahead) out.push({ icon: Glass.ic.up, text: String(r.ahead), color: Pal.primary });
        if (r.behind) out.push({ icon: Glass.ic.down, text: r.behind + " behind", color: Pal.tertiary });
        return out.length ? out : [{ text: "clean", color: Glass.green }];
    }
    function level(l) {
        return l === 0 ? Glass.rowBg : Qt.rgba(Pal.primary.r, Pal.primary.g, Pal.primary.b, [0, 0.3, 0.5, 0.75, 1][l]);
    }

    UiTitle { icon: Glass.ic.branch; title: "Repositories"; context: card.gh.user || "" }

    Repeater {
        model: card.gh.repos || []
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            Rectangle { Layout.preferredWidth: 7; Layout.preferredHeight: 7; radius: 1; color: card.dot(modelData.name) }
            GText { font.weight: Font.Bold; text: modelData.name; color: Glass.textPrimary; font.pixelSize: Glass.fs(12); elide: Text.ElideRight; Layout.maximumWidth: 140 }
            GText { font.weight: Font.DemiBold; text: modelData.branch; color: Glass.textFaint; font.pixelSize: Glass.fs(11); elide: Text.ElideRight; Layout.maximumWidth: 70 }
            Item { Layout.fillWidth: true }
            Repeater {
                model: card.parts(modelData)
                Row {
                    required property var modelData
                    required property int index
                    spacing: 2
                    GText { font.weight: Font.DemiBold; visible: index > 0; text: "· "; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
                    Ph { weight: "bold"; visible: !!modelData.icon; icon: modelData.icon || ""; color: modelData.color; size: 11; anchors.verticalCenter: parent.verticalCenter }
                    GText { text: modelData.text; color: modelData.color; font.pixelSize: Glass.fs(11) }
                }
            }
        }
    }

    UiHair {}

    RowLayout {
        Layout.fillWidth: true
        GText { text: "LAST 26 WEEKS"; color: Glass.textMuted; font.pixelSize: Glass.fs(11); font.letterSpacing: 11 * 0.16 }
        Item { Layout.fillWidth: true }
        GText { font.weight: Font.Bold; text: (card.gh.total || 0) + " contributions"; color: Glass.textPrimary; font.pixelSize: Glass.fs(11) }
    }

    // one column per week, Monday … Sunday down
    Grid {
        id: heat
        readonly property int cols: Math.max(1, (card.gh.weeks || []).length)
        readonly property real cell: (card.width - 32 + 3) / 26 - 3
        Layout.fillWidth: true
        rows: 7
        flow: Grid.TopToBottom
        spacing: 3
        Repeater {
            model: [].concat(...(card.gh.weeks || []))
            Rectangle {
                required property int modelData
                width: heat.cell
                height: heat.cell
                radius: 2
                color: card.level(modelData)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5
        GText { font.weight: Font.DemiBold; text: "less"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        Repeater {
            model: 5
            Rectangle { required property int index; width: 10; height: 10; radius: 2; color: card.level(index) }
        }
        GText { font.weight: Font.DemiBold; text: "more"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        Item { Layout.fillWidth: true }
        GText { font.weight: Font.DemiBold; text: "streak " + (card.gh.streak || 0) + " d"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
    }

    UiNote { visible: !!card.gh.error; text: card.gh.error || ""; color: Glass.red }
}
