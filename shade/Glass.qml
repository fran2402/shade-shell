pragma Singleton
import QtQuick
import Quickshell

// The one set of design tokens for everything in shade: surfaces, text, colours, shape,
// spacing, type, motion and icons. The colours come from the wallpaper via Pal.qml; the building blocks
// (Ui*.qml, GText, Ph) read only these two. See DESIGN.md.
Singleton {
    // type: the shade apps' font (Settings → Appearance → Font, via Cfg) in three weights, SemiBold the
    // lightest. Text that sets a family must also clear font.styleName: qt6ct's "Regular" style name
    // otherwise pins every weight to Regular. GText does both; Canvas text goes through canvasFont().
    readonly property string font: Cfg.font
    readonly property int wBody: Font.DemiBold      // text, captions, hints
    readonly property int wStrong: Font.Bold        // labels, values, section titles
    readonly property int wHeavy: Font.ExtraBold    // titles, the current item
    function canvasFont(px, w) { return (w || wBody) + " " + fs(px) + "px '" + font + "'"; }
    // big clock / word of the day: Maple Mono's CN nerd-font cut, or the chosen font (ExtraBold)
    readonly property string fontDisplay: font === "Maple Mono" ? "Maple Mono NF CN ExtraBold" : font

    // type scale (px) — GText defaults to `body`
    // sizes step from Settings → Appearance → Default font size (Cfg.fontSize, 12 unless changed)
    readonly property int fsBase: Cfg.fontSize
    function fs(n) { return Math.round(n * fsBase / 12); }   // any other size, drawn at 12
    readonly property int fsMicro: fsBase - 3      // keycap labels, tiny badges
    readonly property int fsCaption: fsBase - 2    // notes, legends, sub-lines
    readonly property int fsSmall: fsBase - 1      // secondary text, section labels
    readonly property int fsBody: fsBase           // default
    readonly property int fsLarge: fsBase + 1      // inputs, emphasis
    readonly property int fsTitle: fsBase + 3      // card / dialog titles
    readonly property int fsDisplay: fsBase + 10   // big readouts

    // surfaces
    // clear like kitty (background_opacity 0); 2 % so the layer rule's ignore_alpha = 0 still blurs it
    // Settings → Appearance → Reduce transparency (glass.solid): panels go opaque
    readonly property bool solid: Cfg.get("glass.solid", false)
    readonly property color panel: solid ? panelSolid : Qt.rgba(33 / 255, 37 / 255, 43 / 255, 0.02)
    readonly property color panelSolid: Qt.rgba(Pal.solidRaised.r, Pal.solidRaised.g, Pal.solidRaised.b, 0.90)  // over frozen screenshots (no compositor blur)
    // Settings → Appearance → Outline color (glass.borderColor): "default" (this grey), a palette
    // role (primary / secondary / tertiary: follows the wallpaper) or "#rrggbb". The shell hands it to
    // Hyprland as the active window border (Automation.qml), the wall's frame draws it too.
    readonly property string borderChoice: Cfg.get("glass.borderColor", "default")
    readonly property color border: {
        const c = borderChoice === "primary" ? Pal.primary : borderChoice === "secondary" ? Pal.secondary
                : borderChoice === "tertiary" ? Pal.tertiary : /^#[0-9a-fA-F]{6}$/.test(borderChoice) ? borderChoice : null;
        return c === null ? Qt.rgba(0x95 / 255, 0x9b / 255, 0xa4 / 255, 0xaa / 255) : Qt.rgba(Qt.color(c).r, Qt.color(c).g, Qt.color(c).b, 0.87);
    }
    readonly property int borderWidth: WallFrame.outlineWidth   // = hyprland general.border_size (Settings: glass.border)
    readonly property color highlight: Qt.rgba(1, 1, 1, 0.05)              // 1 px inner top edge
    readonly property color inner: Qt.rgba(1, 1, 1, 0.045)
    readonly property color raised: Qt.rgba(1, 1, 1, 0.06)                 // hovered / selected tile
    readonly property color shadow: Qt.rgba(0, 0, 0, 0.45)
    readonly property color base: Pal.base                                 // contrast reference
    readonly property color solidBase: Pal.solidBase                       // opaque backdrop (workspace map)
    readonly property color solidRaised: Pal.solidRaised                   // opaque, one step up
    readonly property color passBg: Pal.passBg                             // contrast check: pass
    readonly property color failBg: Pal.failBg                             // contrast check: fail

    // text — Material neutrals from the wallpaper (Pal; One Dark's until it answers)
    readonly property color textPrimary: Pal.textPrimary                   // = kitty's foreground
    readonly property color textBody: Pal.textBody
    readonly property color textMuted: Pal.textMuted
    readonly property color textFaint: Pal.textFaint
    readonly property color line: Pal.line
    readonly property color ink: Pal.primaryInk                            // text on accent fills

    // status / category colours, harmonized with the wallpaper (Pal)
    readonly property color blue: Pal.blue
    readonly property color green: Pal.green
    readonly property color red: Pal.red
    readonly property color yellow: Pal.yellow
    readonly property color magenta: Pal.magenta
    readonly property color cyan: Pal.cyan
    readonly property color orange: Pal.orange
    function soft(c, a) { return Qt.rgba(c.r, c.g, c.b, a === undefined ? 0.16 : a); }
    // a stable colour per app name (notification groups)
    readonly property var appColors: Pal.accents              // an app's / sender's colour: one of the wallpaper's accents
    function appColor(name) {
        let h = 0;
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) >>> 0;
        return appColors[h % appColors.length];
    }

    // ---- design language v2 ("Foundations"): the bar popups ----
    // surfaces on the frosted glass, like the 2FA code card (Inner): see-through white steps
    // instead of the sheet's flat hexes; each step a little lighter (hover, selected)
    readonly property color body: Qt.rgba(40 / 255, 44 / 255, 52 / 255, 0.88)   // (unused: the windows are glass)
    readonly property color well: inner                // wells · inputs · stage (= the 2FA code card)
    readonly property color rowBg: inner               // row · button · chip · tile
    readonly property color hoverBg: Qt.rgba(1, 1, 1, 0.12)       // hover · keycap
    readonly property color hair: Qt.rgba(1, 1, 1, 0.08)          // chart grid
    readonly property color divider: Pal.divider                  // 1 px between sections, as in the clipboard
    readonly property color selBg: Qt.rgba(1, 1, 1, 0.10)         // selected · active tab
    readonly property color revealGlow: Qt.rgba(1, 1, 1, 0.10)    // UiReveal: light under the cursor
    readonly property color revealEdge: Qt.rgba(1, 1, 1, 0.28)    // UiReveal: outline lit near the cursor
    readonly property int revealReach: 130                        // UiReveal: light radius, px
    readonly property bool reveal: Cfg.get("glass.reveal", true)  // Settings → Appearance → Reveal on hover
    readonly property color ctrl: Pal.line             // control border · track · chart baseline
    readonly property color tick: Pal.tick             // axis ticks · disabled
    readonly property color frame: border              // window border: hyprland active_border
    readonly property int padY: 14                     // window inset 14 × 16
    readonly property int padX: 16
    readonly property int motionMs: Math.round(120 * motionScale)   // ease-out fade + 4 px rise, no bounce

    // shape and rhythm
    readonly property int rounding: WallFrame.rounding   // = hyprland decoration.rounding (Settings: glass.rounding)
    readonly property int rChip: rounding
    readonly property int rControl: rounding
    readonly property int rWindow: rounding
    readonly property int selOutline: 2                // outline of a selected / on button or tile (hover only lightens)
    readonly property int popRadius: rounding                // outer corners of popups that grow out of the frame
    readonly property int popFillet: rounding                // concave joins between those popups and the frame
    readonly property int s1: 4
    readonly property int s2: 8
    readonly property int s3: 12
    readonly property int s4: 16
    readonly property int s5: 24

    // motion (open 140 ms fade + scale .97 → 1, close 90 ms fade)
    // Settings → Appearance → Animations (motion): off · fast (these values) · smooth (slower)
    readonly property string motion: Cfg.get("motion", "fast")
    readonly property real motionScale: motion === "off" ? 0 : motion === "smooth" ? 1.6 : 1
    readonly property int openMs: Math.round(140 * motionScale)
    readonly property int closeMs: Math.round(90 * motionScale)
    // reduced motion: animations off, or qs started with SHADE_REDUCED_MOTION=1 → fade only, no scale
    readonly property bool reducedMotion: motion === "off" || Quickshell.env("SHADE_REDUCED_MOTION") === "1"

    // Phosphor fonts (all six weights installed in ~/.local/share/fonts)
    readonly property string phRegular: "Phosphor"
    readonly property string phBold: "Phosphor-Bold"
    readonly property string phFill: "Phosphor-Fill"
    readonly property string phDuotone: "Phosphor-Duotone"
    readonly property string phLight: "Phosphor-Light"
    readonly property string phThin: "Phosphor-Thin"

    // Phosphor glyphs: [regular/bold/fill codepoint, duotone back (drawn at 20 %), duotone front]
    // (generated from @phosphor-icons/web 2.1.2 regular + duotone style.css). Draw with Ph.qml.
    readonly property var ic: ({
        eyedropper: ["\ue568", "\ue568", "\ue569"],
        copy: ["\ue1ca", "\ue1ca", "\ue1cb"],
        bell: ["\ue0ce", "\ue0ce", "\ue0cf"],   // bell
        camera: ["\ue10e", "\ue10e", "\ue10f"],   // camera
        music: ["\ue340", "\ue340", "\ue341"],   // music-notes
        envelope: ["\ue214", "\ue214", "\ue215"],   // envelope
        battery: ["\ue0c6", "\ue0c6", "\ue0c7"],   // battery-medium
        batteryEmpty: ["\ue0be", "\ue0be", "\ue0bf"],   // battery-empty
        batteryLow: ["\ue0c4", "\ue0c4", "\ue0c5"],   // battery-low
        batteryHigh: ["\ue0c2", "\ue0c2", "\ue0c3"],   // battery-high
        batteryFull: ["\ue0c0", "\ue0c0", "\ue0c1"],   // battery-full
        batteryCharging: ["\ue0ba", "\ue0ba", "\ue0bb"],   // battery-charging
        wifi: ["\ue4ea", "\ue4ea", "\ue4eb"],   // wifi-high
        speaker: ["\ue44a", "\ue44a", "\ue44b"],   // speaker-high
        download: ["\ue20c", "\ue20c", "\ue20d"],   // download-simple
        globe: ["\ue288", "\ue288", "\ue289"],   // globe
        terminal: ["\ueae8", "\ueae8", "\ueae9"],   // terminal-window
        calendar: ["\ue10a", "\ue10a", "\ue10b"],   // calendar-blank
        keyboard: ["\ue2d8", "\ue2d8", "\ue2d9"],   // keyboard
        bolt: ["\ue2de", "\ue2de", "\ue2df"],   // lightning
        scales: ["\ue750", "\ue750", "\ue751"],   // scales
        flame: ["\ue624", "\ue624", "\ue625"],   // flame
        heartbeat: ["\ue2ac", "\ue2ac", "\ue2ad"],   // heartbeat
        list: ["\ue2f2", "\ue2f2", "\ue2f3"],   // list-bullets
        power: ["\ue3da", "\ue3da", "\ue3db"],   // power
        speakerOff: ["\ue45a", "\ue45a", "\ue45b"],   // speaker-slash
        headphones: ["\ue2a6", "\ue2a6", "\ue2a7"],   // headphones
        mic: ["\ue326", "\ue326", "\ue327"],   // microphone
        micOff: ["\ue328", "\ue328", "\ue329"],   // microphone-slash
        waveform: ["\ue802", "\ue802", "\ue803"],   // waveform
        wifiOff: ["\ue4f2", "\ue4f2", "\ue4f3"],   // wifi-slash
        plug: ["\ueb56", "\ueb56", "\ueb57"],   // plugs
        chartLine: ["\ue154", "\ue154", "\ue155"],   // chart-line
        broadcast: ["\ue0f2", "\ue0f2", "\ue0f3"],   // broadcast
        squaresFour: ["\ue464", "\ue464", "\ue465"],   // squares-four
        appWindow: ["\ue5da", "\ue5da", "\ue5db"],   // app-window
        bluetooth: ["\ue0da", "\ue0da", "\ue0db"],   // bluetooth
        bellOff: ["\ue0d4", "\ue0d4", "\ue0d5"],   // bell-slash
        moon: ["\ue330", "\ue330", "\ue331"],   // moon
        gauge: ["\ue628", "\ue628", "\ue629"],   // gauge
        cpu: ["\ue610", "\ue610", "\ue611"],   // cpu
        thermometer: ["\ue5cc", "\ue5cc", "\ue5cd"],   // thermometer-simple
        memory: ["\ue9c4", "\ue9c4", "\ue9c5"],   // memory
        drives: ["\ue2a0", "\ue2a0", "\ue2a1"],   // hard-drives
        pulse: ["\ue000", "\ue000", "\ue001"],   // pulse
        caretLeft: ["\ue138", "\ue138", "\ue139"],   // caret-left
        caretRight: ["\ue13a", "\ue13a", "\ue13b"],   // caret-right
        dots: ["\ue1fe", "\ue1fe", "\ue1ff"],   // dots-three
        checkCircle: ["\ue184", "\ue184", "\ue185"],   // check-circle
        treemap: ["\ue464", "\ue464", "\ue465"],   // squares-four
        lockSimple: ["\ue308", "\ue308", "\ue309"],   // lock-simple
        arrowDown: ["\ue03e", "\ue03e", "\ue03f"],   // arrow-down
        arrowUp: ["\ue08e", "\ue08e", "\ue08f"],   // arrow-up
        sun: ["\ue472", "\ue472", "\ue473"],   // sun
        sliders2: ["\ue434", "\ue434", "\ue435"],   // sliders-horizontal
        signal: ["\ue144", "\ue144", "\ue145"],   // cell-signal-high
        monitorPlay: ["\ue58c", "\ue58c", "\ue58d"],   // monitor-play
        listChecks: ["\ueadc", "\ueadc", "\ueadd"],   // list-checks
        folder2: ["\ue25a", "\ue25a", "\ue25b"],   // folder-simple
        branch: ["\ue278", "\ue278", "\ue279"],   // git-branch
        hourglass: ["\ue2b8", "\ue2b8", "\ue2b9"],   // hourglass-medium
        envelopeOpen: ["\ue216", "\ue216", "\ue217"],   // envelope-open
        cloudRain: ["\ue1b4", "\ue1b4", "\ue1b5"],   // cloud-rain
        book: ["\ue8f2", "\ue8f2", "\ue8f3"],   // book-open-text
        network: ["\uedde", "\uedde", "\ueddf"],   // network
        quotes: ["\ue660", "\ue660", "\ue661"],   // quotes
        calendarDots: ["\ue7b4", "\ue7b4", "\ue7b5"],   // calendar-dots
        check: ["\ue182", "\ue182", "\ue183"],
        eye: ["\ue220", "\ue220", "\ue221"],
        palette: ["\ue6c8", "\ue6c8", "\ue6c9"],
        stack: ["\ue466", "\ue466", "\ue467"],
        sliders: ["\ue434", "\ue434", "\ue435"],
        tag: ["\ue478", "\ue478", "\ue479"],
        gradient: ["\ueb42", "\ueb42", "\ueb4d"],
        layout: ["\ue6d6", "\ue6d6", "\ue6d7"],
        plus: ["\ue3d4", "\ue3d4", "\ue3d5"],
        save: ["\ue248", "\ue248", "\ue249"],
        pin: ["\ue3e2", "\ue3e2", "\ue3e3"],
        undo: ["\ue038", "\ue038", "\ue039"],
        redo: ["\ue036", "\ue036", "\ue037"],
        folder: ["\ue24a", "\ue24a", "\ue24b"],
        cursor: ["\ue1dc", "\ue1dc", "\ue1dd"],
        arrow: ["\ue092", "\ue092", "\ue093"],
        rect: ["\ue3f0", "\ue3f0", "\ue3f5"],
        circle: ["\ue18a", "\ue18a", "\ue18b"],
        highlighter: ["\uec76", "\uec76", "\uec77"],
        textT: ["\ue48a", "\ue48a", "\ue48b"],
        blur: ["\ue566", "\ue566", "\ue567"],
        step: ["\ue36a", "\ue36a", "\ue36b"],
        crop: ["\ue1d4", "\ue1d4", "\ue1d5"],
        selection: ["\ue69a", "\ue69a", "\ue69b"],
        window: ["\ue5da", "\ue5da", "\ue5db"],
        monitor: ["\ue32e", "\ue32e", "\ue32f"],
        lasso: ["\uedc6", "\uedc6", "\uedc7"],
        record: ["\ue3ee", "\ue3ee", "\ue3f3"],
        timer: ["\ue492", "\ue492", "\ue493"],
        cursorClick: ["\ue7c8", "\ue7c8", "\ue7c9"],
        scan: ["\uebb6", "\uebb6", "\uebb7"],
        pencil: ["\ue3b4", "\ue3b4", "\ue3b5"],
        x: ["\ue4f6", "\ue4f6", "\ue4f7"],
        image: ["\ue2ca", "\ue2ca", "\ue2cb"],
        recent: ["\ue1a0", "\ue1a0", "\ue1a1"],
        shield: ["\ue40c", "\ue40c", "\ue40f"],
        lockOpen: ["\ue30a", "\ue30a", "\ue30b"],
        lock: ["\ue308", "\ue308", "\ue309"],
        key: ["\ue2d6", "\ue2d6", "\ue2d7"],
        qr: ["\ue3e6", "\ue3e6", "\ue3e7"],
        clipboard: ["\ue198", "\ue198", "\ue199"],
        search: ["\ue30c", "\ue30c", "\ue30d"],
        refresh: ["\ue094", "\ue094", "\ue095"],
        smiley: ["\ue436", "\ue436", "\ue437"],
        shapes: ["\uec5e", "\uec5e", "\uec5f"],
        hand: ["\ue580", "\ue580", "\ue581"],
        dog: ["\ue74a", "\ue74a", "\ue74b"],
        food: ["\ue790", "\ue790", "\ue791"],
        plane: ["\ue5d6", "\ue5d6", "\ue5d7"],
        ball: ["\ue716", "\ue716", "\ue717"],
        bulb: ["\ue2dc", "\ue2dc", "\ue2dd"],
        hash: ["\ue2a2", "\ue2a2", "\ue2a3"],
        flag: ["\ue244", "\ue244", "\ue245"],
        squares: ["\ue464", "\ue464", "\ue465"],
        gear: ["\ue270", "\ue270", "\ue271"],
        code: ["\ue1bc", "\ue1bc", "\ue1bd"],
        pen: ["\ue3ac", "\ue3ac", "\ue3ad"],
        brush: ["\ue6f0", "\ue6f0", "\ue6f1"],
        play: ["\ue3d2", "\ue3d2", "\ue3d3"],
        chat: ["\ue168", "\ue168", "\ue169"],
        briefcase: ["\ue0ee", "\ue0ee", "\ue0ef"],
        leaf: ["\ue2da", "\ue2da", "\ue2db"],
        mapPin: ["\ue316", "\ue316", "\ue317"],
        cube: ["\ue1da", "\ue1da", "\ue1db"],
        warning: ["\ue4e0", "\ue4e0", "\ue4e1"],
        fingerprint: ["\ue23e", "\ue23e", "\ue23f"],
        up: ["\ue08e", "\ue08e", "\ue08f"],
        down: ["\ue03e", "\ue03e", "\ue03f"],
        left: ["\ue058", "\ue058", "\ue059"],
        right: ["\ue06c", "\ue06c", "\ue06d"],
        contrast: ["\ue18c", "\ue18c", "\ue18d"],
        crosshair: ["\ue1d6", "\ue1d6", "\ue1d7"],
        export: ["\ueaf0", "\ueaf0", "\ueaf1"],
        textCols: ["\uec96", "\uec96", "\uec97"],
        hand2: ["\ue57c", "\ue57c", "\ue57d"],
        user: ["\ue4c2", "\ue4c2", "\ue4c3"],
        sparkle: ["\ue6a2", "\ue6a2", "\ue6a3"],
        stop: ["\ue46c", "\ue46c", "\ue46d"],
        drag: ["\ue57c", "\ue57c", "\ue57d"],
        // (merged from the retired Glass.ic)
        bt: ["\ue0da", "\ue0da", "\ue0db"],   // bluetooth
        btOff: ["\ue0de", "\ue0de", "\ue0df"],   // bluetooth-slash
        dnd: ["\ue0d4", "\ue0d4", "\ue0d5"],   // bell-slash
        night: ["\ue330", "\ue330", "\ue331"],   // moon
        perf: ["\ue628", "\ue628", "\ue629"],   // gauge
        vol: ["\ue44a", "\ue44a", "\ue44b"],   // speaker-high
        volOff: ["\ue45a", "\ue45a", "\ue45b"],   // speaker-slash
        tune: ["\ue434", "\ue434", "\ue435"],   // sliders-horizontal
        cal: ["\ue10a", "\ue10a", "\ue10b"],   // calendar-blank
        close: ["\ue4f6", "\ue4f6", "\ue4f7"],   // x
        chart: ["\ue154", "\ue154", "\ue155"],   // chart-line
        health: ["\ue2ac", "\ue2ac", "\ue2ad"],   // heartbeat
        note: ["\ue33c", "\ue33c", "\ue33d"],   // music-note
        caretDown: ["\ue136", "\ue136", "\ue137"],   // caret-down
        secure: ["\ue308", "\ue308", "\ue309"],   // lock-simple
        enter: ["\ue782", "\ue782", "\ue783"],   // key-return
        leftRight: ["\ue0a0", "\ue0a0", "\ue0a1"],   // arrows-left-right
        mail: ["\ue218", "\ue218", "\ue219"],   // envelope-simple
        mailOpen: ["\ue21a", "\ue21a", "\ue21b"],   // envelope-simple-open
        here: ["\ueade", "\ueade", "\ueadf"],   // navigation-arrow
        drop: ["\ue210", "\ue210", "\ue211"],   // drop
        wSun: ["\ue472", "\ue472", "\ue473"],   // sun
        wMoon: ["\ue58e", "\ue58e", "\ue58f"],   // moon-stars
        wPartly: ["\ue540", "\ue540", "\ue541"],   // cloud-sun
        wPartlyNight: ["\ue53e", "\ue53e", "\ue53f"],   // cloud-moon
        wCloud: ["\ue1aa", "\ue1aa", "\ue1ab"],   // cloud
        wFog: ["\ue53c", "\ue53c", "\ue53d"],   // cloud-fog
        wRain: ["\ue1b4", "\ue1b4", "\ue1b5"],   // cloud-rain
        wSnow: ["\ue1b8", "\ue1b8", "\ue1b9"],   // cloud-snow
        wStorm: ["\ue1b2", "\ue1b2", "\ue1b3"],   // cloud-lightning
        pause: ["\ue39e", "\ue39e", "\ue39f"],   // pause
        prev: ["\ue5a4", "\ue5a4", "\ue5a5"],   // skip-back
        next: ["\ue5a6", "\ue5a6", "\ue5a7"],   // skip-forward
        trackPlay: ["\ue3d0", "\ue3d0", "\ue3d1"],   // play (the triangle; `play` is play-circle)
        shuffle: ["\ue422", "\ue422", "\ue423"],   // shuffle
        repeat: ["\ue3f6", "\ue3f6", "\ue3f9"],   // repeat
        repeatOnce: ["\ue3f8", "\ue3f8", "\ue3fb"],   // repeat-once
        phone: ["\ue1e0", "\ue1e0", "\ue1e1"],   // device-mobile
        cellFull: ["\ue142", "\ue142", "\ue143"],   // cell-signal-full
        cellHigh: ["\ue144", "\ue144", "\ue145"],   // cell-signal-high
        cellMedium: ["\ue148", "\ue148", "\ue149"],   // cell-signal-medium
        cellLow: ["\ue146", "\ue146", "\ue147"],   // cell-signal-low
        cellNone: ["\ue14a", "\ue14a", "\ue14a"],   // cell-signal-none
        cellOff: ["\ue14e", "\ue14e", "\ue14f"],   // cell-signal-x
        screencast: ["\ue404", "\ue404", "\ue407"],   // screencast
        bellRinging: ["\ue5e8", "\ue5e8", "\ue5e9"],   // bell-ringing
        folderOpen: ["\ue256", "\ue256", "\ue257"],   // folder-open
        disk: ["\ue29e", "\ue29e", "\ue29f"],   // hard-drive
        sunHorizon: ["\ue5b6", "\ue5b6", "\ue5b7"],   // sun-horizon
        fileText: ["\ue23a", "\ue23a", "\ue23b"],   // file-text
        cloudPlain: ["\ue1aa", "\ue1aa", "\ue1ab"],   // cloud
        gradCap: ["\ue62c", "\ue62c", "\ue62d"],   // graduation-cap
        notePencil: ["\ue34c", "\ue34c", "\ue34d"],   // note-pencil
        grip: ["\ueae2", "\ueae2", "\ueae3"],   // dots-six-vertical
        resize: ["\ue0a6", "\ue0a6", "\ue0a7"],   // arrows-out-simple
        reset: ["\ue038", "\ue038", "\ue039"],   // arrow-counter-clockwise
        uv: ["\ue474", "\ue474", "\ue475"],   // sun-dim
        wind: ["\ue5d2", "\ue5d2", "\ue5d3"],   // wind
        umbrella: ["\ue684", "\ue684", "\ue685"],   // umbrella
        clock: ["\ue19a", "\ue19a", "\ue19b"],   // clock
        arrowRight: ["\ue06c", "\ue06c", "\ue06d"],   // arrow-right
        drive: ["\ue29e", "\ue29e", "\ue29f"],   // hard-drive
        thermo: ["\ue5cc", "\ue5cc", "\ue5cd"],   // thermometer-simple
        clip: ["\ue39a", "\ue39a", "\ue39b"],   // paperclip
        star: ["\ue46a", "\ue46a", "\ue46b"],   // star
        openOut: ["\ue5de", "\ue5de", "\ue5df"],   // arrow-square-out
        apps: ["\ue464", "\ue464", "\ue465"],   // squares-four
        file: ["\ue230", "\ue230", "\ue231"],   // file
        calc: ["\ue538", "\ue538", "\ue539"],   // calculator
        currency: ["\ue554", "\ue554", "\ue555"],   // currency-eur
        signOut: ["\ue42a", "\ue42a", "\ue42b"],   // sign-out
        // the bar (Bar.qml)
        lockKey: ["\ue2fa", "\ue2fa", "\ue2fb"],   // lock
        speakerX: ["\ue45c", "\ue45c", "\ue45d"],   // speaker-x
        wifiNone: ["\ue4f0", "\ue4f0", "\ue4f0"],   // wifi-none
        wifiLow: ["\ue4ec", "\ue4ec", "\ue4ed"],   // wifi-low
        wifiMedium: ["\ue4ee", "\ue4ee", "\ue4ef"],   // wifi-medium
        plugSingle: ["\ue946", "\ue946", "\ue947"],   // plug
        package: ["\ue390", "\ue390", "\ue391"],   // package
        volLow: ["\ue44c", "\ue44c", "\ue44d"],   // speaker-low
        volNone: ["\ue44e", "\ue44e", "\ue44f"],   // speaker-none
        sunDim: ["\ue474", "\ue474", "\ue475"],   // sun-dim
        trophy: ["\ue67e", "\ue67e", "\ue67f"],   // trophy
        stocks: ["\ue156", "\ue156", "\ue157"],   // chart-line-up
        coins: ["\ue78e", "\ue78e", "\ue78f"],  // coins
        // desk widgets (DeskTray) and the on-screen keyboard (Osk)
        trash: ["\ue4a6", "\ue4a6", "\ue4a7"],   // trash
        minus: ["\ue32a", "\ue32a", "\ue32b"],   // minus
        backspace: ["\ue0ae", "\ue0ae", "\ue0af"],   // backspace
        shift: ["\ue52e", "\ue52e", "\ue52f"],   // arrow-fat-up
        capsLock: ["\ue522", "\ue522", "\ue523"],   // arrow-fat-line-up
        split: ["\ue870", "\ue870", "\ue871"],   // square-split-horizontal
        move: ["\ue0a4", "\ue0a4", "\ue0a5"],   // arrows-out-cardinal
        command: ["\ue1c4", "\ue1c4", "\ue1c5"],   // command
        noteBlank: ["\ue34a", "\ue34a", "\ue34b"],   // note-blank
        folderPlus: ["\ue25e", "\ue25e", "\ue25f"],   // folder-simple-plus
        rows: ["\ue5a2", "\ue5a2", "\ue5a3"]   // rows
    })
}
