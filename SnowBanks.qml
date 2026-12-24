import QtQuick

Item {
    id: root
    property var piles: []
    property real unit: 1
    property int revision: 0
    property int geometryRevision: 0
    property var reserved: []
    property real monitorWidth: 0
    property real monitorHeight: 0
    property var views: ({})
    property bool initialized: false

    property var spare: []

    // Qt keeps a destroyed Canvas's GPU memory, so banks that leave are hidden
    // and reused, for a pile of the same size if there is one.
    function sync() {
        const next = {}, added = []
        for (const pile of piles) {
            if (views[pile.id]) next[pile.id] = views[pile.id]
            else added.push(pile)
        }
        for (const id of Object.keys(views)) {
            if (next[id]) continue
            views[id].visible = false
            spare.push(views[id])
        }
        for (const pile of added) {
            const same = spare.findIndex(view => view.width === pile.width && view.height === pile.depth)
            next[pile.id] = spare.length ? spare.splice(Math.max(0, same), 1)[0]
                                         : bank.createObject(root, {pile: pile})
        }
        for (const pile of piles) {
            next[pile.id].pile = pile
            next[pile.id].visible = true
        }
        views = next
    }

    onPilesChanged: if (initialized) sync()
    Component.onCompleted: { initialized = true; sync() }

    // A list-position Repeater reassigns existing canvases when a window enters
    // or leaves the monitor, briefly blanking unrelated banks (even the ground).
    // Retain each canvas by bank ID, including its already uploaded texture.
    Component {
        id: bank
        SnowBank {
            unit: root.unit
            geometryRevision: root.geometryRevision
            revision: { root.revision; return pile ? pile.revision : 0 }
            reserved: pile && !pile.ground ? root.reserved : []
            monitorWidth: root.monitorWidth
            monitorHeight: root.monitorHeight
        }
    }
}
