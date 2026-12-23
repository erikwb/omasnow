import QtQuick
import "Flakes.js" as Flakes

// Every flake moves on every tick, so positions are written directly. Bindings
// here would re-evaluate several expressions per flake, 20 times a second.
Item {
    id: root
    property int count: 0
    property int spare: 0
    property real unit: 1
    property var sprites: []

    function update(engine) {
        if (!engine) return
        const flakes = engine.flakes, blown = engine.blown, scale = unit
        if (!sprites.length) collect()
        const items = sprites, shown = active
        if (items.length !== flakes.length + blown.length) return
        let next = 0
        for (let i = 0; i < flakes.length; ++i, ++next) {
            const flake = flakes[i], sprite = items[next]
            if (sprite.type !== flake.type) sprite.type = flake.type
            sprite.x = flake.x * scale
            sprite.y = flake.y * scale
        }
        for (let i = 0; i < blown.length; ++i, ++next) {
            const flake = blown[i]
            if (!flake) {
                if (shown[i]) { shown[i] = 0; items[next].visible = false }
                continue
            }
            const sprite = items[next]
            if (sprite.type !== flake.type) sprite.type = flake.type
            sprite.x = flake.x * scale
            sprite.y = flake.y * scale
            if (!shown[i]) { shown[i] = 1; sprite.visible = true }
        }
    }

    // Which spare sprites are visible, so that idle ones cost nothing.
    property var active: new Uint8Array(0)

    function collect() {
        const items = []
        for (let i = 0; i < repeater.count; ++i) {
            const sprite = repeater.itemAt(i)
            sprite.visible = i < count
            items.push(sprite)
        }
        active = new Uint8Array(spare)
        sprites = items
    }

    Repeater {
        id: repeater
        model: root.count + root.spare
        onItemAdded: root.sprites = []
        onItemRemoved: root.sprites = []
        Image {
            property int type: 0
            visible: false
            width: Flakes.masks[type][0].length * root.unit
            height: Flakes.masks[type].length * root.unit
            source: "assets/flake" + type + ".png"
            smooth: false
            mipmap: false
            antialiasing: false
        }
    }
}
