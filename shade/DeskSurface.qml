import QtQuick
import Quickshell
import Quickshell.Wayland

// One screen's desk (Desk.qml): a full-screen, see-through window holding that screen's widgets
// (DeskItem), input only where they are. On the wallpaper (Bottom layer) normally; in edit mode
// (the tray open) it rises to the Top layer over the windows, takes the whole screen, dims and
// frosts it and shows the grid; a tap on the empty backdrop ends edit mode.
PanelWindow {
    id: surf
    required property var modelData         // the screen
    required property var desk

    screen: modelData
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore     // x, y are screen coordinates
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "shade-desk"   // blurred via hyprland's shade-blur rule
    WlrLayershell.layer: desk.editing ? WlrLayer.Top : WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand     // notes and tasks take typing

    readonly property string screenName: modelData ? modelData.name : ""
    readonly property var fb: WallFrame.bandsFor(modelData)
    // inside the wallpaper frame: where widgets are placed automatically
    readonly property rect area: Qt.rect(fb.L, fb.T, Math.max(0, width - fb.L - fb.R), Math.max(0, height - fb.T - fb.B))

    Component.onCompleted: { desk.surfaces = desk.surfaces.concat([surf]); sync(); }
    Component.onDestruction: if (desk) desk.surfaces = desk.surfaces.filter(s => s !== surf)

    // ---- input: the whole screen while editing, else just the widgets
    mask: Region {
        item: surf.desk.editing ? backdrop : null
        regions: surf.desk.editing ? [] : regs.instances
    }
    Variants {
        id: regs
        model: surf.ids
        Region {
            required property string modelData
            item: surf.itemFor(modelData)
        }
    }

    // ---- this screen's widgets, kept by id: an edit never rebuilds a widget (a note keeps its cursor)
    readonly property var ids: desk.items.filter(it => desk.onScreen(it, screenName)).map(it => it.id)
    onIdsChanged: sync()
    function sync() {
        for (let i = shown.count - 1; i >= 0; i--)
            if (ids.indexOf(shown.get(i).itemId) < 0) shown.remove(i);
        const have = [];
        for (let i = 0; i < shown.count; i++) have.push(shown.get(i).itemId);
        for (const id of ids) if (have.indexOf(id) < 0) shown.append({ itemId: id });
    }
    function itemFor(id) {
        for (let i = 0; i < rep.count; i++) {
            const d = rep.itemAt(i);
            if (d && d.itemId === id) return d;
        }
        return null;
    }
    ListModel { id: shown }

    // ---- edit mode backdrop: dimmed (and so frosted), the grid inside the frame
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.32)
        opacity: surf.desk.editing ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Glass.reducedMotion ? 1 : Glass.openMs } }
        TapHandler { onTapped: surf.desk.setEditing(false) }
        // the usable area: inside the wallpaper frame, between the bars (clock, battery, Wi-Fi …)
        Rectangle {
            x: surf.area.x; y: surf.area.y; width: surf.area.width; height: surf.area.height
            radius: WallFrame.rounding
            color: "transparent"
            border.width: WallFrame.outlineWidth      // the frame's own line, as the tray's outline
            border.color: Glass.border
        }
        Canvas {
            id: grid
            readonly property rect r: surf.area
            x: r.x; y: r.y; width: r.width; height: r.height
            readonly property int cell: surf.desk.cell
            onRChanged: requestPaint()
            onCellChanged: requestPaint()
            // a faint dot on every cell, a brighter one every 6th so the fine grid stays readable
            onPaint: {
                const g = getContext("2d"), c = cell;
                g.reset();
                for (let x = Math.ceil(r.x / c) * c; x < r.x + r.width; x += c)
                    for (let y = Math.ceil(r.y / c) * c; y < r.y + r.height; y += c) {
                        const major = (x / c) % 6 === 0 && (y / c) % 6 === 0;
                        g.fillStyle = major ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.09);
                        g.fillRect(x - r.x - 1, y - r.y - 1, 2, 2);
                    }
            }
        }
    }

    Repeater {
        id: rep
        model: shown
        DeskItem { desk: surf.desk; surface: surf }
    }

    // ---- a widget on its way out of the tray: where it will land
    Rectangle {
        id: ghost
        readonly property var d: surf.desk.drag
        readonly property bool here: !!d && !!surf.desk.trayScreen && surf.desk.trayScreen.name === surf.screenName
                                     && !surf.desk.overTray(surf.screenName, Qt.point(d.x, d.y))
        readonly property var kind: d ? surf.desk.kinds[d.entry.kind] : null
        readonly property var sz: !d ? { w: 0, h: 0 } : d.entry.id ? surf.desk.sizeOf(surf.desk.find(d.entry.id)) : { w: kind.size[0], h: kind.size[1] }
        visible: here
        x: d ? Math.max(0, surf.desk.snap(d.x - sz.w / 2)) : 0
        y: d ? Math.max(0, surf.desk.snap(d.y - Math.min(sz.h / 2, surf.desk.cell))) : 0
        width: sz.w; height: sz.h
        radius: Glass.rWindow
        color: Glass.soft(Pal.primary, 0.14)
        border.width: Glass.selOutline
        border.color: Pal.primary
        Column {
            anchors.centerIn: parent
            spacing: Glass.s1
            Ph { anchors.horizontalCenter: parent.horizontalCenter; icon: ghost.kind ? Glass.ic[ghost.kind.icon] : null; size: 22; color: Pal.primary }
            GText { anchors.horizontalCenter: parent.horizontalCenter; text: ghost.kind ? ghost.kind.name : ""; color: Glass.textPrimary; font.weight: Glass.wStrong }
        }
    }
}
