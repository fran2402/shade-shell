import QtQuick

// One desk widget's content, by its kind (Desk.kinds): what DeskItem shows on the desk and what the
// tray (DeskTray) shows, scaled down, as the preview of a widget that is off the desk.
// Sized by the widget itself: wantW / wantH are the saved size (0 = its own).
Item {
    id: dw
    required property var desk
    required property string itemId
    property var host: null                 // the DeskItem around it (a note's strip moves it); none in the tray
    property bool active: true
    property real wantW: 0
    property real wantH: 0
    property real rw: 0                     // a note being resized: its live size
    property real rh: 0

    readonly property var it: desk.find(itemId) || ({})
    readonly property var kind: desk.kinds[it.kind] || ({})
    readonly property real defW: (kind.size || [300])[0]
    width: loader.item ? loader.item.width : 0
    height: loader.item ? loader.item.height : 0

    Loader {
        id: loader
        active: dw.active
        sourceComponent: ({ weather: weatherC, calendar: calendarC, mail: mailC, tasks: tasksC,
                            folder: folderC, note: noteC, clock: clockC, system: systemC, battery: batteryC,
                            media: mediaC, timer: timerC, github: githubC, word: wordC, clip: clipC, apps: appsC,
                            updates: updatesC, net: netC, sky: skyC, countdown: countdownC, photo: photoC })[dw.it.kind] || null
    }
    Component {
        id: weatherC
        WeatherCard {
            width: dw.wantW || 372; limit: dw.wantH
            w: dw.desk.weather; rain: dw.desk.rain
            relocatable: true; relocating: dw.desk.relocating
            onRelocate: dw.desk.relocateWeather()
            clickable: true
            onClicked: dw.desk.openWeather()
        }
    }
    Component { id: calendarC; CalendarCard { width: dw.wantW || 372; limit: dw.wantH; desk: dw.desk } }
    Component { id: mailC; MailCard { width: dw.wantW || 372; limit: dw.wantH; desk: dw.desk } }
    Component { id: tasksC; TasksCard { width: dw.wantW || 320; limit: dw.wantH } }
    // the newer ones: default width from the kind, height their own until resized
    Component { id: clockC; ClockCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: systemC; SystemCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: batteryC; BatteryCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: mediaC; MediaCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: timerC; TimerCard { width: dw.wantW || dw.defW; limit: dw.wantH || dw.kind.size[1] } }
    Component { id: githubC; GitHubCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: wordC; WordCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: clipC; ClipCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: appsC; AppsCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: updatesC; UpdatesCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: netC; NetCard { width: dw.wantW || dw.defW; limit: dw.wantH } }
    Component { id: skyC; SkyCard { width: dw.wantW || dw.defW; limit: dw.wantH; desk: dw.desk } }
    Component { id: countdownC; CountdownCard { width: dw.wantW || dw.defW; limit: dw.wantH; desk: dw.desk; itemId: dw.itemId } }
    Component { id: photoC; PhotoCard { width: dw.wantW || dw.defW; height: dw.wantH || dw.kind.size[1]; desk: dw.desk; itemId: dw.itemId } }
    Component {
        id: folderC
        Item {
            readonly property real s: dw.wantW > 0 ? dw.wantW / 76 : 1
            width: Math.round(76 * s); height: Math.round(72 * s)
            Folder {
                scale: parent.s; transformOrigin: Item.TopLeft
                name: dw.it.name || ""; path: dw.it.path || ""; icon: Glass.ic[dw.it.icon] || Glass.ic.folder
            }
        }
    }
    Component {
        id: noteC
        NoteCard {
            desk: dw.desk; itemId: dw.itemId; host: dw.host
            width: dw.rw > 0 ? dw.rw : implicitWidth
            height: dw.rh > 0 ? dw.rh : implicitHeight
        }
    }
}
