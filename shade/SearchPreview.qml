import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// The right-hand preview in the search (Search.qml): pictures for images, the start of text
// files, the answer rendered in LaTeX for maths, the full Wiktionary entry (a tab per
// language: pronunciation, etymology, senses), a Wikipedia summary with its picture, and a
// big icon with details for everything else.
//   item: the selected result     launches: how often it was opened from here
Item {
    id: pv
    property var item: null
    property int launches: 0
    property int langIdx: 0             // which language of a definition is shown

    readonly property string kind: item ? item.kind : ""
    // pictures Qt draws itself; everything else with a picture (PDF, video, HEIC, PSD, RAW …) gets a
    // thumbnail from scripts/thumb.py, and keeps its icon until (or unless) that arrives
    readonly property bool isNative: kind === "file" && /\.(png|jpe?g|gif|webp|svg|bmp)$/i.test(item.path)
    readonly property bool needsThumb: kind === "file"
        && /\.(pdf|mp4|mkv|webm|mov|avi|m4v|wmv|flv|mpe?g|ts|3gp|heic|heif|avif|tiff?|psd|xcf|dng|cr2|cr3|nef|arw|orf|rw2|raf|ico)$/i.test(item.path)
    property string thumb: ""
    readonly property bool isImage: isNative || (needsThumb && thumb !== "")
    readonly property bool isText: kind === "file" && /\.(txt|md|typ|tex|bib|py|qml|js|ts|json|ya?ml|toml|ini|conf|cfg|sh|zsh|lua|c|h|cpp|rs|go|kt|java|css|html|csv|log)$/i.test(item.path)
    readonly property bool isTex: kind === "calc" && !!item.png
    readonly property var lang: kind === "define" ? item.def.langs[Math.min(langIdx, item.def.langs.length - 1)] : null
    property string body: ""
    readonly property var a: item && item.a ? item.a : null      // an answer (stock, coin, game, weather, time)

    // keys from the search field: ← → switch a word's language tabs / scroll Wikipedia,
    // PgUp PgDn scroll whatever is long. They return whether they did something.
    function arrow(d) {
        if (kind === "define" && item.def.langs.length > 1) {
            langIdx = (langIdx + d + item.def.langs.length) % item.def.langs.length;
            dictFlick.contentY = 0;
            return true;
        }
        if (kind === "wikipedia") { scrollBy(wikiFlick, d * 80); return true; }
        return false;
    }
    function page(d) {
        const f = kind === "define" ? dictFlick : kind === "wikipedia" ? wikiFlick : pv.isText ? textFlick : null;
        if (f) scrollBy(f, d * (f.height - 40));
    }
    function scrollBy(f, dy) { f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY + dy)); }
    function money(x) { return Number(x).toLocaleString(Qt.locale("en_US"), "f", Math.abs(x) < 10 ? 4 : 2); }

    FileView {
        path: pv.isText ? pv.item.path : ""
        printErrors: false
        onLoaded: pv.body = text().slice(0, 4000)
        onLoadFailed: pv.body = ""
    }
    onItemChanged: {
        body = ""; langIdx = 0; thumb = "";
        thumbProc.running = false;
        thumbLater.restart();           // not `if (needsThumb)`: here it still holds the previous item's value
    }
    // 120 ms after the selection settles, so arrowing through a list doesn't start a job per row;
    // whether this item needs a thumbnail is decided there, once the bindings have caught up
    Timer {
        id: thumbLater; interval: 120
        onTriggered: if (pv.needsThumb) {
            thumbProc.command = ["python3", Quickshell.shellDir + "/scripts/thumb.py", pv.item.path];
            thumbProc.running = true;
        }
    }
    Process {
        id: thumbProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.png && pv.needsThumb && d.path === pv.item.path) pv.thumb = d.png;   // still the same file
                } catch (e) {}
            }
        }
    }

    // a picture file: the picture
    Image {
        anchors.fill: parent
        anchors.bottomMargin: 40
        visible: pv.isImage
        source: pv.isNative ? "file://" + pv.item.path : pv.isImage ? "file://" + pv.thumb : ""
        sourceSize.width: 720
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
    }

    // a text file: its first lines
    Flickable {
        id: textFlick
        anchors.fill: parent
        anchors.bottomMargin: 40
        visible: pv.isText
        clip: true
        contentHeight: bodyTxt.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        GText { id: bodyTxt; width: parent.width; text: pv.body; color: Glass.textBody; font.pixelSize: Glass.fs(11); wrapMode: Text.WrapAnywhere }
    }

    // maths (SymPy): the answer typeset by LaTeX, the decimal value, the LaTeX source
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        visible: pv.isTex
        spacing: 10
        Item { Layout.fillHeight: true }
        Image {
            id: texImg
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: pv.width - 12
            Layout.maximumHeight: pv.height * 0.55
            Layout.preferredWidth: Math.min(implicitWidth, pv.width - 12)
            Layout.preferredHeight: implicitWidth > 0 ? Layout.preferredWidth * implicitHeight / implicitWidth : 0
            source: pv.isTex ? "file://" + pv.item.png : ""
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: false
        }
        GText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            visible: !!(pv.isTex && pv.item.num)
            text: pv.isTex && pv.item.num ? "≈ " + pv.item.num : ""
            color: Glass.cyan
            font.pixelSize: Glass.fs(13)
        }
        Item { Layout.fillHeight: true }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: src.implicitHeight + 12
            radius: Glass.rControl
            color: Qt.rgba(0, 0, 0, 0.25)
            GText {
                id: src
                x: 8; y: 6
                width: parent.width - 16
                text: pv.isTex ? "$$" + pv.item.tex + "$$" : ""
                color: Glass.textFaint
                font.pixelSize: Glass.fs(10)
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 4
                elide: Text.ElideRight
            }
        }
        GText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Enter copies the result · Ctrl+C copies the LaTeX (markdown)"
            color: Glass.tick
            font.pixelSize: Glass.fs(10)
        }
    }

    // a word: its Wiktionary entry, one tab per language
    Flickable {
        id: dictFlick
        anchors.fill: parent
        visible: pv.kind === "define"
        clip: true
        contentHeight: dict.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: dict
            width: parent.width
            spacing: 6
            RowLayout {
                spacing: 8
                GText { text: pv.kind === "define" ? pv.item.def.word : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(22) }
                GText { text: pv.lang && pv.lang.ipa.length ? pv.lang.ipa[0] : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
            }
            Flow {
                Layout.fillWidth: true
                visible: pv.kind === "define" && pv.item.def.langs.length > 1
                spacing: 6
                Repeater {
                    model: pv.kind === "define" ? pv.item.def.langs : []
                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool on: index === pv.langIdx
                        implicitWidth: lt.implicitWidth + 14
                        implicitHeight: lt.implicitHeight + 6
                        radius: Glass.rControl
                        color: on ? Qt.rgba(1, 1, 1, 0.16) : "transparent"
                        border.width: 1
                        border.color: on ? Glass.textPrimary : Glass.divider
                        GText { id: lt; anchors.centerIn: parent; text: modelData.lang; color: parent.on ? Glass.textPrimary : Glass.textFaint; font.pixelSize: Glass.fs(11) }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pv.langIdx = parent.index }
                    }
                }
            }
            GText { visible: !!(pv.lang && pv.lang.etym.length); text: "Etymology"; color: Glass.cyan; font.pixelSize: Glass.fs(11) }
            GText {
                Layout.fillWidth: true
                visible: !!(pv.lang && pv.lang.etym.length)
                text: pv.lang ? pv.lang.etym.join("\n\n") : ""
                color: Glass.textBody
                font.pixelSize: Glass.fs(12)
                wrapMode: Text.Wrap
            }
            Repeater {
                model: pv.lang ? pv.lang.senses : []
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 2
                    GText { text: modelData.pos; color: Glass.cyan; font.pixelSize: Glass.fs(11) }
                    Repeater {
                        model: modelData.defs
                        GText {
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            text: (index + 1) + ". " + modelData
                            color: Glass.textBody
                            font.pixelSize: Glass.fs(12)
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
            GText { text: "Enter opens Wiktionary" + (pv.kind === "define" && pv.item.def.langs.length > 1 ? " · ← → language" : ""); color: Glass.tick; font.pixelSize: Glass.fs(10) }
        }
    }

    // Wikipedia: picture, title, one line, summary
    Flickable {
        id: wikiFlick
        anchors.fill: parent
        visible: pv.kind === "wikipedia"
        clip: true
        contentHeight: wk.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: wk
            width: parent.width
            spacing: 8
            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: status === Image.Ready ? Math.min(150, implicitHeight) : 0
                Layout.maximumWidth: wk.width
                visible: status === Image.Ready
                source: pv.kind === "wikipedia" ? pv.item.w.thumb : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
            }
            GText { Layout.fillWidth: true; text: pv.kind === "wikipedia" ? pv.item.w.title : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(18); wrapMode: Text.Wrap }
            GText { Layout.fillWidth: true; text: pv.kind === "wikipedia" ? pv.item.w.desc : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12); wrapMode: Text.Wrap; visible: text !== "" }
            GText { Layout.fillWidth: true; text: pv.kind === "wikipedia" ? pv.item.w.extract : ""; color: Glass.textBody; font.pixelSize: Glass.fs(12); wrapMode: Text.Wrap }
            GText { text: "Wikipedia · Enter opens the article"; color: Glass.tick; font.pixelSize: Glass.fs(10) }
        }
    }

    // a stock or a coin: price, change, today's line
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        visible: pv.kind === "stock" || pv.kind === "crypto"
        spacing: 6
        readonly property real pct: pv.a ? pv.a.pct : 0
        GText { text: pv.kind === "stock" || pv.kind === "crypto" ? pv.a.name : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
        GText {
            text: pv.kind === "stock" ? pv.money(pv.a.price) + " " + pv.a.currency : pv.kind === "crypto" ? "€" + pv.money(pv.a.eur) : ""
            color: Glass.textPrimary
            font.pixelSize: Glass.fs(30)
        }
        GText {
            text: pv.kind !== "stock" && pv.kind !== "crypto" ? "" : pv.kind === "stock"
                  ? (pv.a.change >= 0 ? "+" : "−") + pv.money(Math.abs(pv.a.change)) + "  (" + (pv.a.pct >= 0 ? "+" : "−") + Math.abs(pv.a.pct) + "%) today"
                  : (pv.a.pct >= 0 ? "+" : "−") + Math.abs(pv.a.pct) + "% in 24 h · $" + pv.money(pv.a.usd)
            color: parent.pct >= 0 ? Glass.green : Glass.red
            font.pixelSize: Glass.fs(13)
        }
        Spark {
            Layout.fillWidth: true
            Layout.preferredHeight: 110
            values: pv.kind === "stock" || pv.kind === "crypto" ? pv.a.spark : []
            ref: pv.a && pv.kind === "stock" && pv.a.prev ? pv.a.prev : NaN
        }
        GText { text: pv.kind === "stock" ? pv.a.symbol + " · " + pv.a.exchange + " · today" : pv.kind === "crypto" ? "last 24 h · CoinGecko" : ""; color: Glass.tick; font.pixelSize: Glass.fs(11) }
        Item { Layout.fillHeight: true }
        GText { text: "Enter opens " + (pv.kind === "stock" ? "Yahoo Finance" : "CoinGecko"); color: Glass.tick; font.pixelSize: Glass.fs(10) }
    }

    // a team: crest, last result, next game
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        visible: pv.kind === "sports"
        spacing: 10
        RowLayout {
            spacing: 10
            Image { Layout.preferredWidth: 40; Layout.preferredHeight: 40; source: pv.kind === "sports" ? pv.a.logo || "" : ""; sourceSize.width: 80; fillMode: Image.PreserveAspectFit; asynchronous: true }
            ColumnLayout {
                spacing: 0
                GText { text: pv.kind === "sports" ? pv.a.team : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(16) }
                GText { text: pv.kind === "sports" ? pv.a.league : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
            }
        }
        Repeater {
            model: pv.kind === "sports" ? [["Last game", pv.a.last], ["Next game", pv.a.next]].filter(g => g[1]) : []
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 4
                GText { text: modelData[0]; color: Glass.cyan; font.pixelSize: Glass.fs(11) }
                Repeater {
                    model: modelData[1].teams
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        Image { Layout.preferredWidth: 20; Layout.preferredHeight: 20; source: modelData.logo; sourceSize.width: 40; fillMode: Image.PreserveAspectFit; asynchronous: true }
                        GText { Layout.fillWidth: true; text: modelData.name; color: modelData.us ? Glass.textPrimary : Glass.textBody; elide: Text.ElideRight }
                        GText { text: modelData.score; color: Glass.textPrimary; font.pixelSize: Glass.fs(16) }
                    }
                }
                GText {
                    text: Qt.formatDateTime(new Date(modelData[1].date), "ddd d MMM · HH:mm") + (modelData[1].status ? " · " + modelData[1].status : "")
                    color: Glass.tick
                    font.pixelSize: Glass.fs(11)
                }
            }
        }
        Item { Layout.fillHeight: true }
        GText { text: "ESPN · Enter opens the team page"; color: Glass.tick; font.pixelSize: Glass.fs(10) }
    }

    // weather somewhere: now and the next days
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        visible: pv.kind === "weather"
        spacing: 6
        GText { text: pv.kind === "weather" ? pv.a.place : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
        GText { text: pv.kind === "weather" ? pv.a.temp + "°  " + pv.a.word : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(28) }
        GText { text: pv.kind === "weather" ? "wind " + pv.a.wind + " km/h · humidity " + pv.a.humidity + "%" : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
        Repeater {
            model: pv.a && pv.kind === "weather" ? pv.a.days : []
            RowLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                GText { Layout.preferredWidth: 50; text: index === 0 ? "Today" : modelData.day; color: Glass.textBody }
                GText { Layout.fillWidth: true; text: modelData.word; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
                GText { text: modelData.lo + "° / " + modelData.hi + "°"; color: Glass.textBody; font.pixelSize: Glass.fs(12) }
            }
        }
        Item { Layout.fillHeight: true }
        GText { text: "Open-Meteo"; color: Glass.tick; font.pixelSize: Glass.fs(10) }
    }

    // the time somewhere
    ColumnLayout {
        anchors.centerIn: parent
        visible: pv.kind === "worldtime"
        spacing: 4
        GText { Layout.alignment: Qt.AlignHCenter; text: pv.a && pv.kind === "worldtime" ? pv.a.time : ""; color: Glass.textPrimary; font.pixelSize: Glass.fs(44) }
        GText { Layout.alignment: Qt.AlignHCenter; text: pv.a && pv.kind === "worldtime" ? pv.a.place : ""; color: Glass.textBody; font.pixelSize: Glass.fs(14) }
        GText { Layout.alignment: Qt.AlignHCenter; text: pv.a && pv.kind === "worldtime" ? pv.a.date + " · " + pv.a.diff : ""; color: Glass.textFaint; font.pixelSize: Glass.fs(12) }
        GText { Layout.alignment: Qt.AlignHCenter; text: pv.a && pv.kind === "worldtime" ? pv.a.tz : ""; color: Glass.tick; font.pixelSize: Glass.fs(11) }
    }

    // everything else: a big icon and the details
    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 20
        visible: !!pv.item && !pv.isImage && !pv.isText && !pv.isTex && !pv.a && pv.kind !== "define" && pv.kind !== "wikipedia"
        spacing: 8
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 72
            Layout.preferredHeight: 72
            Image {
                id: bigImg
                anchors.fill: parent
                visible: !!(pv.item && pv.item.img) && status === Image.Ready
                source: pv.item && pv.item.img ? pv.item.img : ""
                sourceSize.width: 144
                sourceSize.height: 144
                asynchronous: true
            }
            Ph {
                weight: "bold"
                anchors.centerIn: parent
                visible: !bigImg.visible
                icon: pv.item ? pv.item.glyph || "" : ""
                color: pv.kind === "event" && pv.item.ev ? pv.item.ev.color : Glass.textBody
                size: 52
            }
        }
        GText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: pv.item ? pv.item.title : ""
            color: Glass.textPrimary
            font.pixelSize: pv.kind === "calc" ? 26 : 16
            wrapMode: Text.Wrap
        }
        GText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: pv.item ? (pv.kind === "app" ? (pv.item.entry.comment || pv.item.sub) : pv.item.sub) : ""
            color: Glass.textFaint
            font.pixelSize: Glass.fs(12)
            wrapMode: Text.Wrap
        }
        GText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            visible: text !== ""
            text: pv.kind === "app" ? "Application" + (pv.launches ? " · opened " + pv.launches + "×" : "")
                : pv.kind === "calc" ? "Enter copies it"
                : pv.kind === "folder" ? "Enter opens it in elio" : ""
            color: Glass.tick
            font.pixelSize: Glass.fs(11)
        }
    }

    // where a file lives
    GText {
        anchors.bottom: parent.bottom
        width: parent.width
        visible: pv.kind === "file"
        text: pv.kind === "file" ? pv.item.sub : ""
        color: Glass.tick
        font.pixelSize: Glass.fs(11)
        elide: Text.ElideMiddle
    }
}
