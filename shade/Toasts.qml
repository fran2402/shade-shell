import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications

// Pop-ups for new notifications, top-right under the bar, in the widgets' glass: app icon and
// name in its colour, summary and body, the sender's image, a progress bar for "value" hints,
// the actions as buttons, and a line along the foot that runs down the time left (it waits
// while the pointer is on the card). Hidden while the shade is open or Do-not-disturb is on
// (critical ones still show). They only leave the screen — the notification stays in the
// shade until dismissed there.
PanelWindow {
    id: toasts

    required property var shell
    property var shown: []        // Notification objects currently popped up, newest first

    function push(n) {
        if (shell.open) return;
        // do not disturb: nothing, or only critical ones (Settings → Notifications → urgent ones through)
        if (shell.dnd && !(Cfg.get("notify.urgentThrough", true) && n.urgency === NotificationUrgency.Critical)) return;
        // shade-settings: muted apps stay in the panel without a popup; an optional sound
        if (Cfg.get("notify.muted", []).indexOf(n.appName) >= 0) return;
        const sound = Cfg.get("notify.sound", "");
        if (sound.length && Cfg.get("sound.notify", true)) Quickshell.execDetached(["pw-play", sound]);
        shown = [n].concat(shown.filter(x => x !== n)).slice(0, 4);
    }
    function drop(n) { shown = shown.filter(x => x !== n); }

    // a Phosphor icon for the sending app
    function iconFor(n) {
        const k = ((n.appName || "") + " " + (n.desktopEntry || "")).toLowerCase();
        const map = [[/screenshot|grim|shot/, "camera"], [/2fa|otp|auth/, "shield"], [/colou?r/, "eyedropper"],
                     [/accent|keyboard|input/, "keyboard"], [/spotify|music|player|mpris|tidal/, "music"],
                     [/mail|thunderbird|herald|evolution|geary/, "envelope"], [/battery|power|upower/, "battery"],
                     [/network|wifi|nm-applet|bluetooth/, "wifi"], [/volume|audio|pulse|pipewire|sound/, "speaker"],
                     [/update|pacman|package|yay|paru/, "download"], [/zen|firefox|chrom|browser|brave/, "globe"],
                     [/kitty|terminal|foot|alacritty/, "terminal"], [/calendar|gcal|event/, "calendar"],
                     [/telegram|discord|signal|whatsapp|slack|chat|message/, "chat"]];
        for (const [re, ic] of map) if (re.test(k)) return Glass.ic[ic];
        return Glass.ic.bell;
    }
    // an image to show: the notification's own (image-data / image-path), or an icon given as a file
    function imageFor(n) {
        if (n.image) return n.image;
        const ic = n.appIcon || "";
        return ic.startsWith("/") ? "file://" + ic : ic.startsWith("file://") ? ic : "";
    }

    visible: shown.length > 0 && !shell.open
    screen: shell.targetScreen
    // Settings → Notifications → Position: top-right (default), top (centred), bottom-right
    readonly property string pos: Cfg.get("notify.position", "top-right")
    anchors { top: pos !== "bottom-right"; bottom: pos === "bottom-right"; right: pos !== "top" }
    // the corner tiled windows stop at: hyprland's general.gaps_out (top 25, right 27; measured to
    // the outside of the border, as the card's own border is) inside the bars' reserved space
    margins { top: 25; bottom: 25; right: 27 }
    exclusiveZone: 0
    color: "transparent"
    implicitWidth: 380
    implicitHeight: Math.max(1, stack.implicitHeight)

    WlrLayershell.namespace: "shade-toast"           // ^shade.* → hyprland's blur behind the glass
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Connections {
        target: toasts.shell
        function onOpenChanged() { if (toasts.shell.open) toasts.shown = []; }
    }

    ColumnLayout {
        id: stack
        width: parent.width
        spacing: 8

        Repeater {
            // ScriptModel keeps the cards that stay, so a new toast doesn't restart the others
            model: ScriptModel { values: toasts.shown }

            UiPanel {
                id: card
                required property var modelData
                readonly property var n: modelData
                readonly property bool critical: n.urgency === NotificationUrgency.Critical
                readonly property color tint: critical ? Glass.red : Pal.primary          // the wallpaper accent; red only for critical
                readonly property string img: toasts.imageFor(n)
                readonly property var value: n.hints && n.hints.value !== undefined ? Number(n.hints.value) : NaN
                readonly property var acts: (n.actions || []).filter(a => a.identifier !== "default" && a.text)
                readonly property int timeout: critical ? 15000 : (n.expireTimeout > 0 ? Math.min(n.expireTimeout, 15000) : Cfg.get("notify.seconds", 6) * 1000)
                property real life: 1

                Layout.fillWidth: true
                implicitHeight: col.implicitHeight + 26
                border.color: critical ? Glass.red : Glass.border
                clip: true

                // in from the right
                opacity: 0
                transform: Translate { id: slide; x: Glass.reducedMotion || toasts.pos === "top" ? 0 : 28 }
                Component.onCompleted: enter.start()
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: card; property: "opacity"; to: 1; duration: 180 * Glass.motionScale; easing.type: Easing.OutCubic }
                    NumberAnimation { target: slide; property: "x"; to: 0; duration: 220 * Glass.motionScale; easing.type: Easing.OutCubic }
                }
                NumberAnimation {
                    running: true
                    paused: hover.hovered
                    target: card; property: "life"; from: 1; to: 0; duration: card.timeout
                    onFinished: toasts.drop(card.n)
                }
                Connections {
                    target: card.n
                    function onClosed() { toasts.drop(card.n); }
                }
                HoverHandler { id: hover }

                // the card itself: left runs the default action (if any) and hides; right just hides
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        toasts.drop(card.n);
                        if (mouse.button !== Qt.LeftButton) return;
                        const d = (card.n.actions || []).find(a => a.identifier === "default");
                        if (d) d.invoke();
                    }
                }

                ColumnLayout {
                    id: col
                    x: 14; y: 12
                    width: parent.width - 28
                    spacing: 8

                    // app: icon, name in its colour, when, close
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Ph { icon: toasts.iconFor(card.n); weight: "duotone"; size: 15; color: card.tint }
                        GText {
                            Layout.fillWidth: true
                            text: (card.n.appName || "notification").toUpperCase()
                            color: card.tint; font.pixelSize: Glass.fs(10); font.weight: Font.ExtraBold; font.letterSpacing: 10 * 0.16
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: card.critical
                            implicitWidth: urgent.implicitWidth + 12; implicitHeight: 16; radius: 8
                            color: Qt.rgba(Glass.red.r, Glass.red.g, Glass.red.b, 0.2)
                            GText { id: urgent; anchors.centerIn: parent; text: "urgent"; color: Glass.red; font.pixelSize: Glass.fs(9); font.weight: Font.ExtraBold }
                        }
                        GText { font.weight: Font.DemiBold; visible: !hover.hovered; text: "now"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
                        Rectangle {   // close
                            visible: hover.hovered
                            implicitWidth: 18; implicitHeight: 18; radius: Glass.rChip
                            color: closeArea.containsMouse ? Glass.raised : "transparent"
                            Ph { anchors.centerIn: parent; icon: Glass.ic.x; size: 12; color: Glass.textMuted }
                            MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: toasts.drop(card.n) }
                        }
                    }

                    // what it says, the image beside it
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            spacing: 3
                            GText {
                                Layout.fillWidth: true
                                text: card.n.summary || ""
                                color: Glass.textPrimary; font.pixelSize: Glass.fs(13); font.weight: Font.Bold
                                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                            }
                            GText {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: (card.n.body || "").replace(/<[^>]*>/g, "").trim()
                                color: Glass.textMuted; font.pixelSize: Glass.fs(12)
                                wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                            }
                        }
                        ClippingRectangle {
                            visible: card.img !== "" && pic.status === Image.Ready
                            Layout.alignment: Qt.AlignTop
                            implicitWidth: 56; implicitHeight: 56
                            radius: Glass.rControl
                            color: Glass.inner
                            Image {
                                id: pic
                                anchors.fill: parent
                                source: card.img
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(112, 112)
                                asynchronous: true
                            }
                        }
                    }

                    // a value (volume, brightness, a download)
                    RowLayout {
                        visible: !isNaN(card.value)
                        Layout.fillWidth: true
                        spacing: 10
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 6; radius: 3
                            color: Glass.inner
                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(1, card.value / 100)); height: parent.height; radius: 3
                                color: card.tint
                            }
                        }
                        GText { text: Math.round(card.value) + "%"; color: Glass.textBody; font.pixelSize: Glass.fs(10) }
                    }

                    // actions: the first filled, the rest outlined
                    Flow {
                        visible: card.acts.length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: card.acts
                            Rectangle {
                                id: act
                                required property var modelData
                                required property int index
                                readonly property bool primary: index === 0
                                width: actTxt.implicitWidth + 24; height: 26; radius: Glass.rControl
                                color: primary ? (actArea.containsMouse ? Qt.lighter(card.tint, 1.1) : card.tint)
                                               : (actArea.containsMouse ? Qt.rgba(card.tint.r, card.tint.g, card.tint.b, 0.12) : "transparent")
                                border.width: primary ? 0 : 1.5
                                border.color: card.tint
                                GText { id: actTxt; anchors.centerIn: parent; text: act.modelData.text
                                        color: act.primary ? (card.critical ? Glass.ink : Pal.primaryInk) : card.tint; font.pixelSize: Glass.fs(11); font.weight: act.primary ? Font.ExtraBold : Font.DemiBold }
                                MouseArea { id: actArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { act.modelData.invoke(); toasts.drop(card.n); } }
                            }
                        }
                    }
                }

                // time left, along the foot
                Rectangle {
                    anchors.left: parent.left; anchors.bottom: parent.bottom
                    anchors.leftMargin: Glass.borderWidth; anchors.bottomMargin: Glass.borderWidth
                    width: (parent.width - 2 * Glass.borderWidth) * card.life
                    height: 2
                    color: card.tint
                    opacity: hover.hovered ? 0.35 : 0.7
                }
            }
        }
    }
}
