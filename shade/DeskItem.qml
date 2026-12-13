import QtQuick
import Quickshell

// One widget on the desk (DeskSurface), at its grid place from the desk layout (Desk.qml).
// In edit mode a cover takes its input: drag it anywhere (it lands on the grid, the outline shows
// where), onto the tray to take it off the desk, or tap its − badge. A note's own strip drags it
// the same way at any time. A widget not placed yet takes the first free spot from its corner.
Item {
    id: di
    required property string itemId
    required property var desk
    required property var surface

    readonly property var it: desk.find(itemId) || ({})
    readonly property var kind: desk.kinds[it.kind] || ({})
    readonly property bool shown: !kind.online || desk.online

    // live drag offset (screen px); written back, snapped, on release
    property real dx: 0
    property real dy: 0
    property bool dragging: false
    property bool parking: false            // over the tray: let go to take it off the desk

    // ---- size: the saved one (w, h; none = the widget's own), live while the corner is dragged.
    // Cards fit their content to it (UiCard.limit); a folder scales.
    property real rw: 0
    property real rh: 0
    readonly property real wantW: rw > 0 ? rw : (it.w || 0)
    readonly property real wantH: rh > 0 ? rh : (it.h || 0)
    readonly property bool isFolder: it.kind === "folder"
    function resizeTo(w, h) {
        const mn = kind.min || [96, 72], mx = kind.max || [area.width, area.height];
        rw = Math.max(mn[0], Math.min(mx[0], w));
        rh = isFolder ? rw * 72 / 76 : Math.max(mn[1], Math.min(mx[1], h));
    }
    function resizeEnd() {
        if (rw > 0) desk.update(itemId, { w: desk.snap(rw), h: isFolder ? undefined : desk.snap(rh) });
        rw = 0; rh = 0;
    }

    visible: shown && it.x >= 0
    // kept on the screen (a layout from a bigger screen)
    x: Math.max(0, Math.min(surface.width - width, it.x || 0)) + dx
    y: Math.max(0, Math.min(surface.height - height, it.y || 0)) + dy
    z: dragging ? 10 : 0
    width: shown && loader.item ? loader.item.width : 0
    height: shown && loader.item ? loader.item.height : 0
    opacity: parking ? 0.45 : 1

    function dragTo(ddx, ddy, p) {
        dragging = true;
        dx = ddx; dy = ddy;
        parking = desk.overTray(surface.screenName, p);
        desk.parkHover = parking;
    }
    function dragEnd(p) {
        if (desk.overTray(surface.screenName, p)) desk.park(itemId);
        else desk.update(itemId, { x: landX, y: landY });
        dx = 0; dy = 0;
        dragging = false; parking = false; desk.parkHover = false;
    }
    // on the grid, inside the wallpaper frame
    readonly property rect area: surface.area
    readonly property real landX: Math.max(Math.ceil((area.x + desk.cell) / desk.cell) * desk.cell, Math.min(Math.floor((area.x + area.width - width - desk.cell) / desk.cell) * desk.cell, desk.snap(x)))
    readonly property real landY: Math.max(Math.ceil((area.y + desk.cell) / desk.cell) * desk.cell, Math.min(Math.floor((area.y + area.height - height - desk.cell) / desk.cell) * desk.cell, desk.snap(y)))

    // ---- size: reported for free-spot search and the tray's ghost; a widget not placed yet asks for a spot
    onWidthChanged: report()
    onHeightChanged: report()
    readonly property bool unplaced: it.x !== undefined && it.x < 0
    onUnplacedChanged: report()
    Component.onCompleted: report()
    function report() {
        if (width > 0 && height > 0) desk.sizes[itemId] = { w: width, h: height };
        if (width > 0 && unplaced) desk.wantPlace();
    }

    // ---- the widget
    Loader {
        id: loader
        active: di.shown
        sourceComponent: ({ weather: weatherC, calendar: calendarC, mail: mailC, tasks: tasksC,
                            folder: folderC, note: noteC, clock: clockC, system: systemC, battery: batteryC,
                            media: mediaC, timer: timerC, github: githubC, word: wordC, clip: clipC, apps: appsC,
                            updates: updatesC, net: netC, sky: skyC, countdown: countdownC, photo: photoC })[di.it.kind] || null
    }
    Component {
        id: weatherC
        WeatherCard {
            width: di.wantW || 372; limit: di.wantH
            w: di.desk.weather; rain: di.desk.rain
            relocatable: true; relocating: di.desk.relocating
            onRelocate: di.desk.relocateWeather()
            clickable: true
            onClicked: di.desk.openWeather()
        }
    }
    Component { id: calendarC; CalendarCard { width: di.wantW || 372; limit: di.wantH; desk: di.desk } }
    Component { id: mailC; MailCard { width: di.wantW || 372; limit: di.wantH; desk: di.desk } }
    Component { id: tasksC; TasksCard { width: di.wantW || 320; limit: di.wantH } }
    // the newer ones: default width from the kind, height their own until resized
    readonly property real defW: (kind.size || [300])[0]
    Component { id: clockC; ClockCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: systemC; SystemCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: batteryC; BatteryCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: mediaC; MediaCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: timerC; TimerCard { width: di.wantW || di.defW; limit: di.wantH || di.kind.size[1] } }
    Component { id: githubC; GitHubCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: wordC; WordCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: clipC; ClipCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: appsC; AppsCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: updatesC; UpdatesCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: netC; NetCard { width: di.wantW || di.defW; limit: di.wantH } }
    Component { id: skyC; SkyCard { width: di.wantW || di.defW; limit: di.wantH; desk: di.desk } }
    Component { id: countdownC; CountdownCard { width: di.wantW || di.defW; limit: di.wantH; desk: di.desk; itemId: di.itemId } }
    Component { id: photoC; PhotoCard { width: di.wantW || di.defW; height: di.wantH || di.kind.size[1]; desk: di.desk; itemId: di.itemId } }
    Component {
        id: folderC
        Item {
            readonly property real s: di.wantW > 0 ? di.wantW / 76 : 1
            width: Math.round(76 * s); height: Math.round(72 * s)
            Folder {
                scale: parent.s; transformOrigin: Item.TopLeft
                name: di.it.name || ""; path: di.it.path || ""; icon: Glass.ic[di.it.icon] || Glass.ic.folder
            }
        }
    }
    Component {
        id: noteC
        NoteCard {
            desk: di.desk; itemId: di.itemId; host: di
            width: di.rw > 0 ? di.rw : implicitWidth
            height: di.rh > 0 ? di.rh : implicitHeight
        }
    }

    // ---- where it will land
    Rectangle {
        visible: di.dragging && !di.parking
        x: di.landX - di.x; y: di.landY - di.y
        width: di.width; height: di.height
        z: -1
        radius: Glass.rWindow
        color: Glass.soft(Pal.primary, 0.10)
        border.width: Glass.selOutline
        border.color: Glass.soft(Pal.primary, 0.8)
    }

    // ---- edit mode: the cover that drags it, and the − badge
    MouseArea {
        anchors.fill: parent
        z: 5
        enabled: di.desk.editing
        visible: enabled
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        onPressed: m => start = mapToItem(null, m.x, m.y)
        onPositionChanged: m => {
            const p = mapToItem(null, m.x, m.y);
            if (di.dragging || Math.abs(p.x - start.x) + Math.abs(p.y - start.y) > 4)
                di.dragTo(p.x - start.x, p.y - start.y, p);
        }
        onReleased: m => { if (di.dragging) di.dragEnd(mapToItem(null, m.x, m.y)); }
    }
    Rectangle {
        z: 6
        visible: di.desk.editing && !di.dragging
        x: -width / 3; y: -height / 3
        width: 26; height: 26; radius: 13
        color: badge.pressed ? Glass.red : Glass.panelSolid
        border.width: Glass.borderWidth
        border.color: Glass.border
        Ph { anchors.centerIn: parent; icon: Glass.ic.minus; size: 14; color: Glass.textPrimary }
        MouseArea {
            id: badge
            anchors.fill: parent
            anchors.margins: -6
            cursorShape: Qt.PointingHandCursor
            onClicked: di.desk.park(di.itemId)
        }
    }
    // resize from the corner (snaps to the grid on release); a double tap gives back the widget's own size
    Rectangle {
        z: 6
        visible: di.desk.editing && !di.dragging
        x: parent.width - width * 2 / 3; y: parent.height - height * 2 / 3
        width: 26; height: 26; radius: 13
        color: sizer.pressed ? Pal.primary : Glass.panelSolid
        border.width: Glass.borderWidth
        border.color: Glass.border
        Ph { anchors.centerIn: parent; icon: Glass.ic.resize; rotation: 90; size: 13; color: sizer.pressed ? Pal.primaryInk : Glass.textPrimary }
        MouseArea {
            id: sizer
            anchors.fill: parent
            anchors.margins: -6
            preventStealing: true
            cursorShape: Qt.SizeFDiagCursor
            property point start
            property size from
            onPressed: m => { start = mapToItem(null, m.x, m.y); from = Qt.size(di.width, di.height); }
            onPositionChanged: m => {
                if (!pressed) return;
                const p = mapToItem(null, m.x, m.y);
                di.resizeTo(from.width + p.x - start.x, from.height + p.y - start.y);
            }
            onReleased: di.resizeEnd()
            onDoubleClicked: { di.rw = 0; di.rh = 0; di.desk.update(di.itemId, { w: undefined, h: undefined }); }
        }
    }
}
