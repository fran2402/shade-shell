import QtQuick
import Quickshell
import Quickshell.Io

// Sticky notes on the desktop (Desk.qml): each note is its own window (StickyNote.qml) that
// you drag by its top strip, resize from the corner, recolour and type into. Saved in
// ~/.local/share/shade/stickies.json as {notes: [{id, x, y, w, h, color, text}]}; color is a
// key of `colors` or a custom "#RRGGBB" (picked in the colour picker).
// There is always at least one note; + on a note adds another.
Scope {
    id: st
    required property var shell         // its colorPicker picks a note's custom colour

    // tints for the frosted glass: saturated, so a thin layer of them still reads as the colour
    readonly property var colors: ({
        yellow: "#ffd23f", orange: "#ff8c42", green: "#5ee07a", blue: "#3d9bff", pink: "#ff5fa8"
    })
    readonly property var notes: store.notes || []
    function tintOf(c) { return colors[c] || (/^#[0-9a-fA-F]{6}$/.test(c || "") ? c : colors.yellow); }

    function blank(x, y) {
        return { id: Date.now().toString(36), x: x, y: y, w: 260, h: 220, color: "yellow", text: "" };
    }
    function find(id) { return notes.find(n => n.id === id) || null; }
    function update(id, patch) { store.notes = notes.map(n => n.id === id ? Object.assign({}, n, patch) : n); }
    function add(from) { store.notes = notes.concat([blank(from.x + 32, from.y + 32)]); }
    function remove(id) {
        // the last note is emptied instead, so there is always one to type into
        if (notes.length <= 1) update(id, { text: "" });
        else store.notes = notes.filter(n => n.id !== id);
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/share/shade/stickies.json"
        printErrors: false
        onAdapterUpdated: writeAdapter()
        onLoaded: if (st.notes.length === 0) store.notes = [st.blank(520, 640)]
        onLoadFailed: {
            Quickshell.execDetached(["mkdir", "-p", Quickshell.env("HOME") + "/.local/share/shade"]);
            store.notes = [st.blank(520, 640)];
        }
        JsonAdapter {
            id: store
            property var notes: []
        }
    }

    // keyed by id: editing a note keeps its window (and the cursor) in place
    Variants {
        model: st.notes.map(n => n.id)
        StickyNote { stickies: st }
    }
}
