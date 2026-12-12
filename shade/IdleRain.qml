import QtQuick
import QtQuick.Layouts

// Rain radar on the idle screen (Idle.qml): when it starts or stops in the next 2 hours, and
// the rain rate as an area curve (dashed line: where light rain turns moderate, 2.5 mm/h).
//   r: scripts/rain.py output
IdleCard {
    id: c
    property var r: ({})
    Layout.preferredWidth: 380
    spacing: 10

    readonly property color tint: Pal.primary
    readonly property var v: r.mmh || []
    readonly property bool ok: !!r.head

    IdleHead { title: "rain radar"; note: "next 2 h"; dot: c.tint }
    GText { font.weight: Font.DemiBold; visible: !c.ok; text: c.r.error ? "offline" : "…"; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }

    RowLayout {
        visible: c.ok
        spacing: 14
        Ph { weight: "bold"; icon: c.r.wet || c.v.some(x => x >= 0.1) ? Glass.ic.wRain : Glass.ic.wCloud; color: c.tint; size: 30}
        ColumnLayout {
            spacing: 2
            GText { text: c.r.head || ""; color: c.r.wet ? c.tint : Glass.green; font.pixelSize: Glass.fs(16) }
            GText { text: c.r.sub || ""; color: Glass.textMuted; font.pixelSize: Glass.fs(11) }
        }
    }

    Canvas {
        id: graph
        visible: c.ok && c.v.length > 1
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 50
        onVisibleChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections { target: c; function onVChanged() { graph.requestPaint(); } }
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const v = c.v;
            if (v.length < 2) return;
            const hi = Math.max(3, Math.max(...v) * 1.15), base = height - 2;
            const X = i => i / (v.length - 1) * width, Y = y => base - y / hi * (base - 4);
            // light / moderate
            ctx.setLineDash([3, 4]);
            ctx.strokeStyle = Glass.divider;
            ctx.lineWidth = 1;
            ctx.beginPath(); ctx.moveTo(0, Y(2.5)); ctx.lineTo(width, Y(2.5)); ctx.stroke();
            ctx.setLineDash([]);
            ctx.beginPath();
            ctx.moveTo(X(0), Y(v[0]));
            for (let i = 1; i < v.length; i++) {        // smooth through the midpoints
                const mx = (X(i - 1) + X(i)) / 2;
                ctx.bezierCurveTo(mx, Y(v[i - 1]), mx, Y(v[i]), X(i), Y(v[i]));
            }
            ctx.strokeStyle = c.tint;
            ctx.lineWidth = 2;
            ctx.lineJoin = "round";
            ctx.stroke();
            ctx.lineTo(width, height); ctx.lineTo(0, height); ctx.closePath();
            const g = ctx.createLinearGradient(0, 0, 0, height);
            g.addColorStop(0, Qt.rgba(c.tint.r, c.tint.g, c.tint.b, 0.45));
            g.addColorStop(1, Qt.rgba(c.tint.r, c.tint.g, c.tint.b, 0.05));
            ctx.fillStyle = g;
            ctx.fill();
        }
    }
    RowLayout {
        visible: graph.visible
        Layout.fillWidth: true
        GText { font.weight: Font.DemiBold; text: "now"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        Item { Layout.fillWidth: true }
        GText { font.weight: Font.DemiBold; text: "+1 h"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
        Item { Layout.fillWidth: true }
        GText { font.weight: Font.DemiBold; text: "+2 h"; color: Glass.textFaint; font.pixelSize: Glass.fs(10) }
    }
}
