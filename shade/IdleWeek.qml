import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// "This week" on the idle screen (Idle.qml): Monday to Sunday as columns, the day's hours
// down the side (08–20, widened to fit), events as blocks in their calendar's colour (faded
// once they're over), all-day events as dashed boxes along the top, and a line at now.
//   days: scripts/events.py output .days, starting at `monday`
IdleCard {
    id: wk
    property var days: ({})
    property date now
    property date monday
    property string note             // e.g. "J.W.S.T. in 2 h 49 m"

    Layout.preferredWidth: 660
    spacing: 10

    readonly property string todayIso: Qt.formatDate(now, "yyyy-MM-dd")
    readonly property int nowMin: now.getHours() * 60 + now.getMinutes()
    readonly property var week: [0, 1, 2, 3, 4, 5, 6].map(i => new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + i))
    function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function evs(d) { return days[iso(d)] || []; }

    // hours shown, in minutes: 08–20 at least, widened to whole hours that fit the week
    readonly property var range: {
        let lo = 8 * 60, hi = 20 * 60;
        for (const d in days)
            for (const e of days[d])
                if (!e.allday) { lo = Math.min(lo, e.s); hi = Math.max(hi, e.e); }
        return [Math.floor(lo / 60) * 60, Math.min(1440, Math.ceil(hi / 60) * 60)];
    }
    readonly property bool anyAllDay: week.some(d => evs(d).some(e => e.allday))
    readonly property int count: week.reduce((n, d) => n + evs(d).length, 0)

    // side by side when they overlap: each timed event gets a lane; lanes = most at once that day
    function laid(d) {
        const t = evs(d).filter(e => !e.allday).slice().sort((a, b) => a.s - b.s);
        const ends = [];
        const out = t.map(e => {
            let l = ends.findIndex(x => x <= e.s);
            if (l < 0) { l = ends.length; ends.push(0); }
            ends[l] = e.e;
            return { e: e, lane: l };
        });
        return out.map(o => Object.assign({ lanes: ends.length }, o));
    }

    readonly property int gutter: 28
    readonly property int gap: 8

    IdleHead { title: "this week"; note: wk.note; dot: Glass.orange; noteColor: Glass.textBody }

    // ---- day names
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: wk.gutter
        spacing: wk.gap
        Repeater {
            model: wk.week
            GText {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDate(modelData, "ddd d").toLowerCase()
                color: wk.iso(modelData) === wk.todayIso ? Pal.primary : Glass.textMuted
                font.pixelSize: Glass.fs(11)
            }
        }
    }

    // ---- all-day strip, the hours, the columns
    Item {
        id: grid
        Layout.fillWidth: true
        Layout.preferredHeight: 170 + strip
        Layout.fillHeight: true             // stretches with the mail card beside it
        readonly property int strip: wk.anyAllDay ? 22 : 0
        readonly property real colW: (width - wk.gutter - 6 * wk.gap) / 7
        readonly property real span: wk.range[1] - wk.range[0]
        function yAt(min) { return strip + (min - wk.range[0]) / span * (height - strip); }

        Repeater {
            model: Math.floor(grid.span / 240) + 1      // a label every 4 hours
            GText { font.weight: Font.DemiBold;
                required property int index
                x: 0
                y: Math.min(grid.height - height, Math.max(grid.strip, grid.yAt(wk.range[0] + index * 240) - height / 2))
                text: String(Math.floor((wk.range[0] + index * 240) / 60) % 24).padStart(2, "0")
                color: Glass.textFaint
                font.pixelSize: Glass.fs(10)
            }
        }

        Repeater {
            model: wk.week
            Item {
                id: day
                required property var modelData
                required property int index
                readonly property bool today: wk.iso(modelData) === wk.todayIso
                readonly property bool past: wk.iso(modelData) < wk.todayIso
                x: wk.gutter + index * (grid.colW + wk.gap)
                width: grid.colW
                height: grid.height

                // all-day: dashed boxes on top
                Row {
                    width: parent.width
                    height: grid.strip - 6
                    spacing: 3
                    Repeater {
                        model: wk.evs(day.modelData).filter(e => e.allday)
                        Item {
                            id: ad
                            required property var modelData
                            width: (day.width - 3 * (wk.evs(day.modelData).filter(e => e.allday).length - 1)) / wk.evs(day.modelData).filter(e => e.allday).length
                            height: parent.height
                            opacity: day.past ? 0.5 : 1
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: ad.modelData.color
                                    strokeWidth: 1
                                    strokeStyle: ShapePath.DashLine
                                    dashPattern: [3, 3]
                                    fillColor: "transparent"
                                    startX: 0.5; startY: 0.5
                                    PathLine { x: ad.width - 0.5; y: 0.5 }
                                    PathLine { x: ad.width - 0.5; y: ad.height - 0.5 }
                                    PathLine { x: 0.5; y: ad.height - 0.5 }
                                    PathLine { x: 0.5; y: 0.5 }
                                }
                            }
                            GText {
                                anchors.fill: parent
                                anchors.leftMargin: 4; anchors.rightMargin: 2
                                verticalAlignment: Text.AlignVCenter
                                text: ad.modelData.title
                                color: Qt.lighter(ad.modelData.color, 1.4)
                                font.pixelSize: Glass.fs(9)
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // the column
                Rectangle {
                    y: grid.strip
                    width: parent.width
                    height: parent.height - grid.strip
                    radius: Glass.rControl
                    color: day.today ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.025)
                    border.width: day.today ? 1 : 0
                    border.color: Pal.primary
                }

                // timed events
                Repeater {
                    model: wk.laid(day.modelData)
                    Rectangle {
                        id: blk
                        required property var modelData
                        readonly property var e: modelData.e
                        readonly property bool over: day.past || (day.today && e.e <= wk.nowMin)
                        readonly property real w: (day.width - 4) / modelData.lanes
                        x: 2 + modelData.lane * w
                        y: grid.yAt(e.s) + 1
                        width: w - (modelData.lanes > 1 ? 2 : 0)
                        height: Math.max(14, grid.yAt(e.e) - grid.yAt(e.s) - 2)
                        radius: 3
                        color: Qt.rgba(Qt.color(e.color).r, Qt.color(e.color).g, Qt.color(e.color).b, over ? 0.35 : 0.85)
                        clip: true
                        GText {
                            anchors.fill: parent
                            anchors.margins: 3
                            anchors.leftMargin: 4
                            text: blk.e.title
                            color: blk.over ? Glass.textBody : Glass.ink
                            font.pixelSize: Glass.fs(10)
                            wrapMode: Text.Wrap
                            maximumLineCount: Math.max(1, Math.floor((blk.height - 4) / 13))
                            elide: Text.ElideRight
                        }
                    }
                }

                // now
                Rectangle {
                    visible: day.today && wk.nowMin >= wk.range[0] && wk.nowMin <= wk.range[1]
                    x: -3
                    width: parent.width + 6
                    y: grid.yAt(wk.nowMin)
                    height: 1.5
                    color: Pal.primary
                }
            }
        }
    }

    // ---- legend
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Shape {
            visible: wk.anyAllDay
            implicitWidth: 12; implicitHeight: 10
            ShapePath {
                strokeColor: Glass.textMuted; strokeWidth: 1; strokeStyle: ShapePath.DashLine; dashPattern: [2, 2]
                fillColor: "transparent"
                startX: 0.5; startY: 0.5
                PathLine { x: 11.5; y: 0.5 }
                PathLine { x: 11.5; y: 9.5 }
                PathLine { x: 0.5; y: 9.5 }
                PathLine { x: 0.5; y: 0.5 }
            }
        }
        GText { visible: wk.anyAllDay; text: "all day"; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
        Item { Layout.fillWidth: true }
        GText { text: wk.count === 0 ? "nothing this week" : wk.count + (wk.count === 1 ? " event" : " events") + " this week"; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
    }
}
