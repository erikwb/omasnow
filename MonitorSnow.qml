pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "SnowEngine.js" as Engine

Item {
    id: root
    required property var screen
    required property var controller
    property var geometry: null
    property var engine: null
    property var piles: []
    property int frame: 0
    property int pileFrame: 0
    property int geometryRevision: 0
    readonly property real unit: Math.round(controller.bounded("pixelSize", 1, 1, 4)) / back.devicePixelRatio
    readonly property int count: Math.round(controller.bounded("flakes", 100, 0, 2000))
    readonly property int windowDepth: Math.round(controller.bounded("windowDepth", 15, 0, 150))
    readonly property int groundDepth: Math.round(controller.bounded("groundDepth", 50, 0, 250))
    readonly property bool running: controller.active && geometry !== null && !geometry.asleep
        && !(controller.settings.hideOnFullscreen !== false && geometry.fullscreen)

    function rebuild() {
        if (back.width <= 0 || back.height <= 0 || !geometry) return
        const width = Math.round(back.width / unit), height = Math.round(back.height / unit)
        if (engine && engine.width === width && engine.height === height && engine.flakes.length === count)
            repaintBanks()
        else
            engine = Engine.create(width, height, count)
        syncGeometry()
        redraw()
    }

    // A hidden surface may have dropped its textures.
    function repaintBanks() {
        engine.piles.forEach(Engine.damageAll)
        ++pileFrame
    }

    function redraw() {
        falling.update(engine)
        ++frame
    }

    function syncGeometry() {
        if (!geometry) { piles = []; return }
        if (settle.running) return
        if (!engine) { settle.start(); return }
        Engine.syncGeometry(engine, geometry, unit, windowDepth, groundDepth)
        piles = engine.piles
        ++geometryRevision
        ++pileFrame
    }

    function statistics() {
        return {running: running, flakes: engine ? engine.flakes.length : 0,
                blownFlakes: engine ? engine.blown.filter(flake => flake !== null).length : 0,
                wind: engine ? engine.wind : 0,
                banks: piles.length, frames: frame, unit: unit,
                meanFallSpeed: engine && engine.flakes.length
                    ? engine.flakes.reduce((sum, flake) => sum + flake.dy, 0) * 20 / engine.flakes.length : 0,
                snowPixels: piles.reduce((sum, pile) => sum + pile.pixels.reduce((a, b) => a + b, 0), 0)}
    }

    onGeometryChanged: syncGeometry()
    onRunningChanged: if (running && engine) repaintBanks()
    onUnitChanged: settle.restart()
    onCountChanged: rebuild()
    onWindowDepthChanged: syncGeometry()
    onGroundDepthChanged: syncGeometry()
    Component.onCompleted: { controller.views[screen.name] = root; rebuild() }
    Component.onDestruction: delete controller.views[screen.name]

    Connections {
        target: root.controller
        function onClearSnow() {
            if (root.engine) { Engine.clear(root.engine); ++root.pileFrame; root.redraw() }
        }
    }

    // A surface that returns after fullscreen or sleep reports several wrong
    // sizes and scales first. Rebuilding for those would discard all the snow.
    Timer {
        id: settle
        interval: 100
        onTriggered: root.rebuild()
    }

    Timer {
        interval: 50
        running: root.running && root.engine !== null
        repeat: true
        onTriggered: {
            Engine.tick(root.engine, root.controller.settings.wind !== false)
            root.redraw()
            if (root.engine.dirty) {
                ++root.pileFrame
                root.engine.dirty = false
            }
        }
    }

    PanelWindow {
        id: back
        screen: root.screen
        visible: root.running
        color: "transparent"
        mask: Region {}
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "omasnow-falling"
        // Keep every snow pixel below application windows. The compositor
        // handles occlusion during moves and animations without IPC latency.
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        onWidthChanged: settle.restart()
        onHeightChanged: settle.restart()

        FlakeLayer {
            id: falling
            count: root.engine ? root.count : 0
            spare: root.engine ? root.engine.blown.length : 0
            unit: root.unit
        }

        SnowBanks {
            piles: root.piles
            unit: root.unit
            geometryRevision: root.geometryRevision
            revision: root.pileFrame
            reserved: root.geometry ? root.geometry.reserved : []
            monitorWidth: back.width
            monitorHeight: back.height
        }
    }
}
