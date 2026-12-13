import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray

// The bars (replace waybar): top, side (left) and bottom on every screen, each sitting in the
// middle of the wallpaper frame's blur band. Settings → Bar places the modules (settings.json
// "bar.layout": {top|side|bottom: {start, end}, hidden}), live; bar.seconds, workspaces.count and
// updates.every tune them. Modules that open a popover say which (BarItem.pop); readouts come from
// BarData.
//
//   qs -c shade ipc call bar updates    count the pending updates again (after an upgrade)
//
// Space: each edge reserves gap + its bar's thickness (a hidden window per edge, so the order the
// compositor lays them out in doesn't matter); the wall frame adds its gap again, so every bar has
// `gap` px on both sides inside its band. The bars themselves ignore the reserved space.
Scope {
    id: bars

    required property var shell
    readonly property var pops: shell.popovers

    readonly property var defaults: ({
        top: { start: ["window"], end: ["volume", "wifi", "battery", "clock"] },
        side: { start: ["workspaces"], end: ["lock", "restart", "shutdown"] },
        bottom: { start: ["media"], end: ["keyboard", "tray", "tools", "cpu", "temp", "memory", "disk", "power", "updates"] },
        hidden: []
    })
    readonly property var layout: {
        const l = Cfg.get("bar.layout", null);
        return l && l.top ? l : defaults;
    }

    // sizes (scale with Settings → Appearance → Default font size, as waybar's did)
    readonly property int gap: WallFrame.gap
    readonly property int thick: Glass.fs(37)          // top and bottom bar height
    readonly property int sideThick: Glass.fs(42)      // side bar width
    readonly property int textPx: Glass.fs(13)
    readonly property int iconPx: Glass.fs(15)
    function reserve(edge) { return gap + (edge === "side" ? sideThick : thick); }
    function band(edge) {                              // = WallFrame.bands(): reserved + gap + adjust
        const a = WallFrame.adjust || [];
        return reserve(edge) + gap + (a[{ side: 0, top: 1, bottom: 3 }[edge]] || 0);
    }

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: bars.sink ? [bars.sink] : [] }

    IpcHandler {
        target: "bar"
        function updates(): void { BarData.checkUpdates(); }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: scr
            required property var modelData

            Reserve { screen: scr.modelData; edge: "top"; size: bars.reserve("top") }
            Reserve { screen: scr.modelData; edge: "side"; size: bars.reserve("side") }
            Reserve { screen: scr.modelData; edge: "bottom"; size: bars.reserve("bottom") }

            BarWindow { screen: scr.modelData; edge: "top"; host: bars }
            BarWindow { screen: scr.modelData; edge: "side"; host: bars }
            BarWindow { screen: scr.modelData; edge: "bottom"; host: bars }
        }
    }

    // reserves an edge's space, nothing else (no input, nothing drawn)
    component Reserve: PanelWindow {
        property string edge
        property int size
        anchors {
            left: true
            right: edge !== "side"
            top: edge !== "bottom"
            bottom: edge !== "top"
        }
        implicitWidth: 1
        implicitHeight: 1
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: size
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "bar-reserve"
    }

    component BarText: GText {
        font.pixelSize: Glass.fs(13)
        font.weight: Glass.wStrong
        color: Glass.textPrimary
    }
    component BarIcon: Ph {
        size: Glass.fs(15)
        color: Glass.textPrimary
        renderType: Text.NativeRendering        // FreeType, like the bar's text
        heavy: true                             // as heavy as waybar's icons
        transform: Translate { y: -1 }      // Phosphor's ink sits a pixel low: level with the text
    }

    // a readout on the bar: icon + value, a click opens the usage popover
    component Readout: BarItem {
        id: ro
        property var icon
        property string value
        property color tint: Glass.textPrimary
        pop: "usage"
        padX: bar.side ? 0 : Glass.fs(7)
        marginX: 0
        BarIcon { icon: ro.icon; color: ro.tint }
        BarText { text: ro.value; color: ro.tint }
    }

    // log out / restart / shut down: each asks first (Confirm.qml)
    component Session: BarItem {
        id: se
        property var icon
        property string action
        onClicked: bar.host.shell.confirmAsk(action)
        BarIcon { icon: se.icon }
    }

    // one bar: its band of the frame, start modules at the left / top, end modules at the right / bottom
    component BarWindow: PanelWindow {
        id: win
        required property var host
        property string edge
        readonly property bool side: edge === "side"
        readonly property var pops: host.pops
        readonly property int thick: side ? host.sideThick : host.thick
        // where the window starts along its edge (popover anchors)
        readonly property int offset: side ? host.reserve("top") : host.reserve("side")
        readonly property var mods: host.layout[edge] || ({ start: [], end: [] })

        anchors {
            left: true
            right: !side
            top: edge !== "bottom"
            bottom: edge !== "top"
        }
        margins.top: side ? host.reserve("top") : 0
        margins.left: side ? 0 : host.reserve("side")
        implicitWidth: side ? host.band("side") : 0
        implicitHeight: side ? 0 : host.band(edge)
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "bar"          // not shade-*: the bar draws no glass, so no blur rule

        // what sits where: the side bar from just above the frame's top edge (its first module's text
        // at the edge) down to the screen's bottom (its last module level with the bottom bar); the top
        // and bottom bars from the side bar's edge, so their first text starts at the frame's left edge
        Item {
            id: area
            x: win.side ? host.gap : 0
            y: win.side ? 0 : host.gap
            width: win.side ? win.thick : parent.width
            height: win.side ? parent.height : win.thick

            BarRow {
                anchors.left: parent.left
                anchors.top: win.side ? parent.top : undefined
                // the side bar's first number starts right under the frame's top outline (measured:
                // with the outline's width alone, its top row still touched the line)
                anchors.topMargin: win.side ? WallFrame.outlineWidth + 1 : 0
                anchors.verticalCenter: win.side ? undefined : parent.verticalCenter
                bar: win
                ids: win.mods.start || []
            }
            BarRow {
                anchors.right: parent.right
                anchors.bottom: win.side ? parent.bottom : undefined
                anchors.verticalCenter: win.side ? undefined : parent.verticalCenter
                // the bottom module's pill level with the bottom bar's pills
                anchors.bottomMargin: win.side ? host.gap + (host.thick - Glass.fs(30)) / 2 - Glass.fs(2) : 0
                anchors.rightMargin: win.side ? 0 : Glass.fs(12)
                bar: win
                ids: win.mods.end || []
            }
        }
        function module(id) {
            return ({ window: windowMod, workspaces: workspacesMod, volume: volumeMod, wifi: wifiMod,
                      battery: batteryMod, clock: clockMod, tray: trayMod, tools: toolsMod, media: mediaMod,
                      cpu: cpuMod, temp: tempMod, memory: memoryMod, disk: diskMod, power: powerMod,
                      updates: updatesMod, keyboard: keyboardMod, lock: lockMod, restart: restartMod, shutdown: shutdownMod })[id] || null;
        }

        // ---- the focused window's title (this screen's) ----
        readonly property var monitor: Hyprland.monitorFor(win.screen)
        readonly property string title: {
            const ws = monitor ? monitor.activeWorkspace : null;
            const tops = ws ? ws.toplevels.values : [];
            if (!tops.length) return "";
            const a = Hyprland.activeToplevel;
            const t = a && a.workspace === ws ? a : tops[0];
            let s = t ? t.title || "" : "";
            for (const r of [/^(.*) - Brave Search$/, /^(.*) - Brave$/, /^(.*) - Chromium$/, /^(.*) - Outlook$/, /^(.*) Microsoft Teams$/]) {
                const m = r.exec(s);
                if (m) { s = m[1]; break; }
            }
            return s.length > 120 ? s.slice(0, 119) + "…" : s;
        }
        Component {
            id: windowMod
            BarItem {
                bar: win
                interactive: false
                wanted: win.title.length > 0
                padX: Glass.fs(8)                    // first on the bar: its text starts at the frame's edge
                marginX: 0
                BarText { text: win.title }
            }
        }

        // ---- workspaces: the ones that exist, and at least 1 … workspaces.count ----
        readonly property var wsIds: {
            const n = Cfg.get("workspaces.count", 1), ids = [];
            for (let i = 1; i <= n; i++) ids.push(i);
            for (const w of Hyprland.workspaces.values) if (w.id > 0 && ids.indexOf(w.id) < 0) ids.push(w.id);
            return ids.sort((a, b) => a - b);
        }
        Component {
            id: workspacesMod
            GridLayout {
                flow: win.side ? GridLayout.TopToBottom : GridLayout.LeftToRight
                rowSpacing: 0
                columnSpacing: 0
                Repeater {
                    model: win.wsIds
                    BarItem {
                        id: wsItem
                        required property int modelData
                        readonly property bool active: win.monitor && win.monitor.activeWorkspace
                                                        && win.monitor.activeWorkspace.id === modelData
                        bar: win
                        pop: "workspaces"               // a click also opens the overview
                        padX: win.side ? 0 : Glass.fs(6)
                        marginX: win.side ? 0 : Glass.fs(2)
                        padY: win.side ? Glass.fs(3) : Glass.fs(5)
                        marginY: 0
                        onClicked: win.pops.dispatch(["hl.dsp.focus({ workspace = " + modelData + " })", "workspace " + modelData])
                        BarText {
                            text: modelData
                            color: wsItem.active ? Glass.textPrimary : Glass.textMuted
                            font.weight: wsItem.active ? Glass.wHeavy : Glass.wStrong
                        }
                    }
                }
            }
        }

        // ---- volume: scroll changes it (volume.sh: Settings' step), a click opens the sound popover ----
        Component {
            id: volumeMod
            BarItem {
                id: vo
                readonly property var audio: host.sink ? host.sink.audio : null
                readonly property real vol: audio ? audio.volume : 0
                readonly property bool muted: !audio || audio.muted
                bar: win
                pop: "sound"
                onScrolled: steps => Quickshell.execDetached([Quickshell.shellDir + "/scripts/volume.sh", steps > 0 ? "up" : "down"])
                BarIcon {
                    icon: vo.muted ? Glass.ic.speakerX
                        : [Glass.ic.volNone, Glass.ic.volLow, Glass.ic.volLow, Glass.ic.speaker][Math.min(3, Math.floor(vo.vol * 4))]
                }
                BarText { visible: !vo.muted; text: Math.round(vo.vol * 100) + "%" }
            }
        }

        // ---- network: Wi-Fi name and strength, or the wired device ----
        readonly property var netDevs: Networking.devices.values
        readonly property var wifiNet: {
            for (const d of netDevs) if (d.type === DeviceType.Wifi && d.connected)
                for (const n of d.networks.values) if (n.connected) return n;
            return null;
        }
        readonly property var wired: netDevs.find(d => d.type === DeviceType.Wired && d.connected) || null
        Component {
            id: wifiMod
            BarItem {
                bar: win
                pop: "wifi"
                BarIcon {
                    icon: win.wifiNet ? [Glass.ic.wifiNone, Glass.ic.wifiLow, Glass.ic.wifiMedium, Glass.ic.wifi][Math.min(3, Math.floor(win.wifiNet.signalStrength * 4))]
                        : win.wired ? Glass.ic.network : Glass.ic.wifiOff
                }
                BarText { text: win.wifiNet ? win.wifiNet.name : win.wired ? win.wired.name : "Not connected" }
            }
        }

        // ---- battery ----
        readonly property var bat: UPower.displayDevice
        readonly property int batPct: Math.round(bat.percentage * 100)
        readonly property bool batCharging: bat.state === UPowerDeviceState.Charging
        readonly property bool batPlugged: !batCharging && !UPower.onBattery
        readonly property bool batCritical: batPct <= 15 && UPower.onBattery
        Component {
            id: batteryMod
            BarItem {
                bar: win
                pop: "battery"
                wanted: win.bat.ready && win.bat.isLaptopBattery
                alert: win.batCritical             // on battery and nearly empty: a blinking red pill
                spacing: Glass.fs(4)
                BarIcon {
                    icon: [Glass.ic.batteryEmpty, Glass.ic.batteryLow, Glass.ic.battery, Glass.ic.batteryHigh, Glass.ic.batteryFull][Math.min(4, Math.floor(win.batPct / 20))]
                }
                Ph {
                    visible: win.batCharging || win.batPlugged
                    icon: win.batCharging ? Glass.ic.bolt : Glass.ic.plugSingle
                    size: Glass.fs(11)
                    color: Glass.textPrimary
                    renderType: Text.NativeRendering
                    heavy: true
                    transform: Translate { y: -1 }
                    Layout.rightMargin: Glass.fs(4)
                }
                BarText { text: win.batPct + "%" }
            }
        }

        // ---- clock: opens the shade (calendar) ----
        SystemClock { id: clock; precision: Cfg.get("bar.seconds", false) ? SystemClock.Seconds : SystemClock.Minutes }
        Component {
            id: clockMod
            BarItem {
                bar: win
                pop: "calendar"
                BarText {
                    text: clock.date.toLocaleString(Qt.locale("en_US"),
                              Cfg.get("bar.seconds", false) ? "HH:mm:ss ddd, MMM dd" : "HH:mm ddd, MMM dd")
                }
            }
        }

        // ---- tray ----
        Component {
            id: trayMod
            GridLayout {
                flow: win.side ? GridLayout.TopToBottom : GridLayout.LeftToRight
                rowSpacing: 0
                columnSpacing: 0
                Repeater {
                    model: SystemTray.items
                    BarItem {
                        id: ti
                        required property var modelData
                        bar: win
                        padX: win.side ? 0 : Glass.fs(8)
                        marginX: 0
                        function menu() {
                            const p = ti.mapToItem(null, 0, win.side ? 0 : ti.height);
                            modelData.display(win, win.side ? p.x + ti.width : p.x, p.y);
                        }
                        onClicked: modelData.onlyMenu && modelData.hasMenu ? menu() : modelData.activate()
                        onRightClicked: if (modelData.hasMenu) menu()
                        onMiddleClicked: modelData.secondaryActivate()
                        onScrolled: steps => modelData.scroll(steps, false)
                        IconImage {
                            source: ti.modelData.icon
                            implicitSize: Glass.fs(16)
                            asynchronous: true
                        }
                    }
                }
            }
        }

        // ---- tools drawer: clipboard, colour picker, 2FA, emoji (right click: icons) ----
        Component {
            id: toolsMod
            GridLayout {
                flow: win.side ? GridLayout.TopToBottom : GridLayout.LeftToRight
                rowSpacing: 0
                columnSpacing: 0
                BarItem {
                    bar: win
                    padX: win.side ? 0 : Glass.fs(7)
                    marginX: 0
                    onClicked: BarData.toggleTools()
                    BarIcon { icon: BarData.toolsOpen ? Glass.ic.caretRight : Glass.ic.caretLeft }
                }
                Repeater {
                    model: BarData.toolsOpen ? [
                        { icon: Glass.ic.clipboard, ipc: ["clipboard", "toggle"] },
                        { icon: Glass.ic.eyedropper, ipc: ["colorpicker", "toggle"] },
                        { icon: Glass.ic.shield, ipc: ["twofa", "toggle"] },
                        { icon: Glass.ic.smiley, ipc: ["picker", "emoji"], right: ["picker", "icons"] }
                    ] : []
                    BarItem {
                        id: tool
                        required property var modelData
                        bar: win
                        padX: win.side ? 0 : Glass.fs(7)
                        marginX: 0
                        onClicked: Quickshell.execDetached(["qs", "-c", "shade", "ipc", "call"].concat(modelData.ipc))
                        onRightClicked: if (modelData.right) Quickshell.execDetached(["qs", "-c", "shade", "ipc", "call"].concat(modelData.right))
                        BarIcon { icon: tool.modelData.icon }
                    }
                }
                BarItem {
                    bar: win
                    interactive: false
                    padX: win.side ? 0 : Glass.fs(16)
                    marginX: 0
                    BarText { text: win.side ? "—" : "|" }
                }
            }
        }

        // ---- media: cava, previous / play state / next, and the track (opens the music popover) ----
        readonly property var player: Media.player
        readonly property bool mediaShown: !!player && (BarData.playing || BarData.cavaGrace)
        Component {
            id: mediaMod
            GridLayout {
                property bool wanted: win.mediaShown
                flow: win.side ? GridLayout.TopToBottom : GridLayout.LeftToRight
                rowSpacing: 0
                columnSpacing: 0
                BarItem {
                    bar: win
                    visible: BarData.cava.length > 0 && !win.side
                    padX: Glass.fs(8)                // first on the bar: its text starts at the frame's edge
                    marginX: 0
                    onClicked: if (win.player) win.player.togglePlaying()
                    BarText { text: BarData.cava }
                }
                BarItem {
                    bar: win
                    padX: win.side ? 0 : Glass.fs(6)
                    marginX: 0
                    visible: BarData.playing
                    onClicked: if (win.player) win.player.previous()
                    BarIcon { icon: Glass.ic.prev }
                }
                BarItem {
                    bar: win
                    padX: win.side ? 0 : Glass.fs(6)
                    marginX: 0
                    onClicked: if (win.player) win.player.togglePlaying()
                    BarIcon { icon: win.player && win.player.isPlaying ? Glass.ic.trackPlay : Glass.ic.pause }
                }
                BarItem {
                    bar: win
                    padX: win.side ? 0 : Glass.fs(6)
                    marginX: 0
                    visible: BarData.playing
                    onClicked: if (win.player) win.player.next()
                    BarIcon { icon: Glass.ic.next }
                }
                BarItem {
                    bar: win
                    pop: "music"
                    visible: !win.side
                    padX: Glass.fs(10)
                    marginX: 0
                    BarText {
                        readonly property string full: win.player ? (win.player.trackTitle || "") + ": " + (win.player.trackArtist || "") : ""
                        text: full.length > 50 ? full.slice(0, 49) + "…" : full
                    }
                }
            }
        }

        // ---- readouts (a click opens the usage popover) ----
        Component { id: cpuMod; Readout { bar: win; icon: Glass.ic.cpu; value: BarData.cpu + "%" } }
        Component { id: tempMod; Readout { bar: win; icon: Glass.ic.thermometer; value: BarData.temp + "°"; tint: BarData.hot ? Glass.red : Glass.textPrimary } }
        Component { id: memoryMod; Readout { bar: win; icon: Glass.ic.memory; value: BarData.mem + "%" } }
        Component { id: diskMod; Readout { bar: win; icon: Glass.ic.disk; value: BarData.disk + "%" } }
        Component {
            id: powerMod
            Readout {
                bar: win
                wanted: BarData.hasPower
                icon: Glass.ic.bolt
                value: (BarData.charging ? "+" : "") + BarData.watts.toFixed(1) + " W"
                tint: BarData.charging ? Glass.green : Glass.textPrimary
            }
        }
        Component {
            id: updatesMod
            Readout {
                bar: win
                wanted: BarData.updates > 0
                pop: ""                             // a click upgrades instead
                icon: Glass.ic.package
                value: BarData.updates
                tint: Glass.yellow
                onClicked: BarData.upgrade()
            }
        }

        // ---- the on-screen keyboard (Osk.qml), for the touchscreen ----
        Component {
            id: keyboardMod
            BarItem {
                bar: win
                onClicked: win.host.shell.osk.setOpen(!win.host.shell.osk.open)
                BarIcon { icon: Glass.ic.keyboard; color: win.host.shell.osk.open ? Pal.primary : Glass.textPrimary }
            }
        }

        // ---- session ----
        Component { id: lockMod; Session { bar: win; icon: Glass.ic.lockKey; action: "logout" } }
        Component { id: restartMod; Session { bar: win; icon: Glass.ic.redo; action: "restart" } }
        Component { id: shutdownMod; Session { bar: win; icon: Glass.ic.power; action: "shutdown" } }
    }
}
