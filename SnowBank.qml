import QtQuick

// Repaints only the few pixels where snow landed or blew off. Falling flakes use
// seven cached GPU textures; there is no fullscreen Canvas repaint loop.
Canvas {
    id: root
    required property var pile
    required property real unit
    property int revision: 0
    property int geometryRevision: 0
    property var reserved: []
    property real monitorWidth: 0
    property real monitorHeight: 0
    x: { geometryRevision; return pile ? pile.x * unit : 0 }
    y: { geometryRevision; return pile ? (pile.y - pile.depth) * unit : 0 }
    width: pile ? pile.width : 0
    height: pile ? pile.depth : 0
    scale: unit
    transformOrigin: Item.TopLeft
    smooth: false
    antialiasing: false
    // The part of the bank outside reserved bar space, in bank pixels.
    // Application windows occlude this bottom-layer surface in the compositor,
    // so only the bar needs a manual cutout.
    property var shown: ({left: 0, top: 0, right: 0, bottom: 0})
    property bool stale: true

    function repaint() {
        stale = true
        requestPaint()
    }

    // Moving a bank moves its texture. Repaint only if the bar cutout changed.
    function updateShown() {
        if (!pile) return
        const next = {left: 0, top: 0, right: pile.width, bottom: pile.depth}
        if (reserved.length === 4) {
            const y = pile.y - pile.depth
            if (reserved[0] > 0) next.left = Math.max(0, Math.round(reserved[0] / unit) - pile.x)
            if (reserved[1] > 0) next.top = Math.max(0, Math.round(reserved[1] / unit) - y)
            if (reserved[2] > 0) next.right = Math.min(pile.width, Math.round((monitorWidth - reserved[2]) / unit) - pile.x)
            if (reserved[3] > 0) next.bottom = Math.min(pile.depth, Math.round((monitorHeight - reserved[3]) / unit) - y)
        }
        if (next.left === shown.left && next.top === shown.top
            && next.right === shown.right && next.bottom === shown.bottom) return
        shown = next
        repaint()
    }

    Component.onCompleted: updateShown()
    onRevisionChanged: requestPaint()
    onGeometryRevisionChanged: updateShown()
    onReservedChanged: updateShown()
    onUnitChanged: updateShown()
    onMonitorWidthChanged: updateShown()
    onMonitorHeightChanged: updateShown()
    onPileChanged: { updateShown(); repaint() }
    onAvailableChanged: if (available) repaint()
    onPaint: {
        if (!pile || pile.width <= 0 || pile.depth <= 0) return
        const ctx = getContext("2d")
        const pixels = pile.pixels, width = pile.width, visible = shown
        let areas = pile.damage
        pile.damage = []
        // Qt also asks for a paint by itself, for example after a resize.
        if (stale || !areas.length) {
            ctx.reset()
            areas = [{left: 0, top: 0, right: width, bottom: pile.depth}]
            stale = false
        }
        ctx.fillStyle = "#fffafa"
        for (const area of areas) {
            ctx.clearRect(area.left, area.top, area.right - area.left, area.bottom - area.top)
            const left = Math.max(area.left, visible.left), right = Math.min(area.right, visible.right)
            const bottom = Math.min(area.bottom, visible.bottom)
            for (let row = Math.max(area.top, visible.top); row < bottom; ++row) {
                let start = -1
                for (let column = left; column <= right; ++column) {
                    const filled = column < right && pixels[row * width + column]
                    if (filled && start < 0) start = column
                    if (!filled && start >= 0) {
                        ctx.fillRect(start, row, column - start, 1)
                        start = -1
                    }
                }
            }
        }
    }
}
