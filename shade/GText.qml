import QtQuick

// Text for everything in shade: the shade font (Glass.font) at Glass.fsBody in the body colour,
// SemiBold unless an instance asks for Glass.wStrong / wHeavy (Font.Bold / ExtraBold).
Text {
    color: Glass.textBody
    font.family: Glass.font
    font.styleName: ""          // see Glass.font: else qt6ct pins every weight to Regular
    font.pixelSize: Glass.fsBody
    font.weight: Glass.wBody
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
}
