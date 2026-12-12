import QtQuick

// Transparency checkerboard behind colour swatches and icon previews.
Canvas {
    property int cell: 6
    property color dark: Glass.tick
    property color light: Glass.textMuted
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onDarkChanged: requestPaint()
    onLightChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.fillStyle = dark; g.fillRect(0, 0, width, height);
        g.fillStyle = light;
        for (let y = 0; y < height; y += cell)
            for (let x = ((y / cell) % 2) * cell; x < width; x += 2 * cell) g.fillRect(x, y, cell, cell);
    }
}
