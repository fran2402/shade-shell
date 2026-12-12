import QtQuick

// A squarified treemap (usage popover): one box per folder, area ∝ size. Folders nothing
// changed in for 30 days are orange (the others take the wallpaper's accents, Pal.accents); hover a box for its name and size (`hovered`).
//   items: [{name, size, untouched}, ...] largest first
Item {
    id: tm
    property var items: []
    property var hovered: null
    readonly property real gap: 4

    implicitHeight: 190

    function human(b) {
        return b >= 1e12 ? (b / 1e12).toFixed(1) + " TB" : b >= 1e9 ? (b / 1e9).toFixed(1) + " GB"
             : Math.round(b / 1e6) + " MB";
    }

    // Bruls et al.: lay boxes in rows along the short side while that keeps them squarer
    readonly property var boxes: {
        const list = (items || []).filter(i => i.size > 0);
        const sum = list.reduce((a, i) => a + i.size, 0);
        if (!sum || width <= 0 || height <= 0) return [];
        const scale = width * height / sum;
        let x = 0, y = 0, w = width, h = height;
        const out = [];
        const worst = (row, s) => {
            const t = row.reduce((a, r) => a + r.a, 0), mx = Math.max(...row.map(r => r.a)), mn = Math.min(...row.map(r => r.a));
            return Math.max(s * s * mx / (t * t), t * t / (s * s * mn));
        };
        const place = row => {
            const t = row.reduce((a, r) => a + r.a, 0);
            if (w >= h) {                                   // a column on the left
                const cw = t / h;
                let yy = y;
                for (const r of row) { out.push({ item: r.item, x: x, y: yy, w: cw, h: r.a / cw }); yy += r.a / cw; }
                x += cw; w -= cw;
            } else {                                        // a row along the top
                const rh = t / w;
                let xx = x;
                for (const r of row) { out.push({ item: r.item, x: xx, y: y, w: r.a / rh, h: rh }); xx += r.a / rh; }
                y += rh; h -= rh;
            }
        };
        let row = [];
        for (const it of list) {
            const c = { item: it, a: it.size * scale };
            const s = Math.min(w, h);
            if (!row.length || worst(row.concat([c]), s) <= worst(row, s)) row.push(c);
            else { place(row); row = [c]; }
        }
        if (row.length) place(row);
        return out;
    }

    Repeater {
        model: tm.boxes
        Rectangle {
            id: box
            required property var modelData
            required property int index
            readonly property bool roomy: width > 64 && height > 40
            x: modelData.x + tm.gap / 2
            y: modelData.y + tm.gap / 2
            width: Math.max(1, modelData.w - tm.gap)
            height: Math.max(1, modelData.h - tm.gap)
            radius: 2
            color: modelData.item.untouched ? Glass.orange : Pal.accents[index % Pal.accents.length]
            opacity: hover.hovered ? 1 : 0.88
            HoverHandler {
                id: hover
                onHoveredChanged: tm.hovered = hovered ? box.modelData.item : (tm.hovered === box.modelData.item ? null : tm.hovered)
            }
            GText {
                visible: box.roomy
                x: 8; y: 6
                width: parent.width - 16
                text: box.modelData.item.name
                color: Glass.ink
                font.pixelSize: Glass.fs(12)
                elide: Text.ElideRight
            }
            GText {
                visible: box.roomy
                x: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                text: tm.human(box.modelData.item.size)
                color: Glass.ink
                font.pixelSize: Glass.fs(12)
            }
        }
    }
}
