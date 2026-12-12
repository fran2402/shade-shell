pragma Singleton
import QtQuick
import Quickshell

// The cursor for UiReveal, one per window: a single HoverHandler on the window's content item,
// so every reveal surface in that window can light its outline when the cursor is merely NEAR
// it (Windows 10 border reveal), not only when it is over it. Created on first use; it dies
// with the window (it is the content item's child).
Singleton {
    id: rv
    // mutated in place, never reassigned: a reassignment would re-run every reader's binding
    readonly property var trackers: []      // [{ root, handler }]

    readonly property Component trackerType: Component { HoverHandler {} }

    function tracker(root) {
        if (!root) return null;
        for (let i = trackers.length - 1; i >= 0; i--)
            if (!trackers[i].handler) trackers.splice(i, 1);  // windows that closed
        const t = trackers.find(t => t.root === root);
        if (t) return t.handler;
        const h = trackerType.createObject(root, { parent: root });
        trackers.push({ root: root, handler: h });
        return h;
    }
}
