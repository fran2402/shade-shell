import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// "Are you sure?" before lock / sleep / log out / restart / shut down — wherever they come from
// (side bar buttons, keybinds, the shade's footer, search):
//   qs -c shade ipc call confirm ask restart|shutdown|sleep|lock|logout
//   qs -c shade ipc call confirm ask power        a menu of all five (choosing is the yes)
// Enter = the focused button (the action by default), ← → / Tab move, Esc or a click outside cancels.
// Colours are the wallpaper's (Pal): the focused button is filled with the primary colour.
Scope {
    id: cf
    required property var shell
    property string action: ""          // "" = closed
    property int focusIdx: 0

    readonly property var actions: ({
        lock: { title: "Lock", ask: "Lock the screen?", note: "Your apps keep running.", icon: Glass.ic.lock,
                cmd: ["hyprlock"] },
        sleep: { title: "Sleep", ask: "Go to sleep?", note: "Everything stays as it is; wake with any key.", icon: Glass.ic.night,
                 cmd: ["systemctl", "suspend"] },
        logout: { title: "Log out", ask: "Log out?", note: "All apps will be closed.", icon: Glass.ic.signOut,
                  cmd: ["sh", "-c", "hyprctl dispatch 'hl.dsp.exit()' | grep -qx ok || hyprctl dispatch exit"] },
        restart: { title: "Restart", ask: "Restart the computer?", note: "All apps will be closed.", icon: Glass.ic.refresh,
                   cmd: ["systemctl", "reboot"] },
        shutdown: { title: "Shut down", ask: "Shut down the computer?", note: "All apps will be closed.", icon: Glass.ic.power,
                    cmd: ["systemctl", "poweroff"] }
    })
    readonly property var menu: ["lock", "sleep", "logout", "restart", "shutdown"]
    // the buttons shown: the menu, or Cancel + the one action
    readonly property var buttons: action === "power" ? menu : action ? ["cancel", action] : []

    function ask(a) {
        if (a !== "power" && !actions[a]) return;
        action = a;
        focusIdx = a === "power" ? 0 : 1;          // single action: its button is the default
    }
    function cancel() { action = ""; }
    function press(b) {
        cancel();
        if (b === "cancel" || !actions[b]) return;
        // a moment for the dialog (and its keyboard grab) to go before locking / sleeping
        Quickshell.execDetached(["sh", "-c", 'sleep 0.25; exec "$@"', "_"].concat(actions[b].cmd));
    }

    IpcHandler {
        target: "confirm"
        function ask(action: string): void { cf.ask(action); }
        function cancel(): void { cf.cancel(); }
    }

    PanelWindow {
        id: win
        visible: cf.action !== ""
        screen: cf.shell.focusedScreen()
        implicitWidth: box.implicitWidth
        implicitHeight: box.implicitHeight
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "shade-confirm"      // blurred + faded like the other pop-ups
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: cf.action !== "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        onVisibleChanged: if (visible) keys.forceActiveFocus()

        UiPanel {
            id: box
            anchors.fill: parent
            implicitWidth: Math.max(360, col.implicitWidth + 48)
            implicitHeight: col.implicitHeight + 44

            Item {
                id: keys
                focus: true
                Keys.onPressed: event => {
                    const n = cf.buttons.length;
                    if (event.key === Qt.Key_Escape) cf.cancel();
                    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) cf.focusIdx = (cf.focusIdx + 1) % n;
                    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) cf.focusIdx = (cf.focusIdx - 1 + n) % n;
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) cf.press(cf.buttons[cf.focusIdx]);
                    else return;
                    event.accepted = true;
                }
            }

            ColumnLayout {
                id: col
                anchors.centerIn: parent
                spacing: 14

                // one action: icon, question, what happens
                ColumnLayout {
                    visible: cf.action !== "power" && cf.action !== ""
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 6
                    Ph {
                        weight: "bold"
                        Layout.alignment: Qt.AlignHCenter
                        icon: cf.actions[cf.action] ? cf.actions[cf.action].icon : ""
                        color: Pal.primary
                        size: 36
                    }
                    GText { Layout.alignment: Qt.AlignHCenter; text: cf.actions[cf.action] ? cf.actions[cf.action].ask : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(16) }
                    GText { Layout.alignment: Qt.AlignHCenter; text: cf.actions[cf.action] ? cf.actions[cf.action].note : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
                }
                GText { visible: cf.action === "power"; Layout.alignment: Qt.AlignHCenter; text: "Power"; color: Glass.textPrimary; font.pixelSize: Glass.fs(16) }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Repeater {
                        model: cf.buttons
                        Rectangle {
                            id: btn
                            required property string modelData
                            required property int index
                            readonly property var a: cf.actions[modelData] || null
                            readonly property bool on: index === cf.focusIdx
                            readonly property bool menuStyle: cf.action === "power"
                            implicitWidth: menuStyle ? 88 : Math.max(110, label.implicitWidth + 32)
                            implicitHeight: menuStyle ? 84 : 36
                            radius: Glass.rControl
                            color: on ? Pal.primary : (area.containsMouse ? Glass.hoverBg : Glass.rowBg)
                            border.width: on ? 0 : 1
                            border.color: Glass.ctrl
                            UiReveal {}
                            Accessible.role: Accessible.Button
                            Accessible.name: a ? a.title : "Cancel"
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                Ph {
                                    weight: "bold"
                                    visible: btn.menuStyle
                                    Layout.alignment: Qt.AlignHCenter
                                    icon: btn.a ? btn.a.icon : ""
                                    color: btn.on ? Pal.primaryInk : Pal.secondary
                                    size: 24
                                }
                                GText {
                                    id: label
                                    Layout.alignment: Qt.AlignHCenter
                                    text: btn.a ? btn.a.title : "Cancel"
                                    color: btn.on ? Pal.primaryInk : Glass.textBody
                                    font.pixelSize: Glass.fs(13)
                                    font.weight: btn.on ? Font.Bold : Font.DemiBold
                                }
                            }
                            MouseArea {
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: cf.focusIdx = btn.index
                                onClicked: cf.press(btn.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    HyprlandFocusGrab {
        active: cf.action !== ""
        windows: [win]
        onCleared: cf.cancel()
    }
}
