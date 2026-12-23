import QtQuick
import QtTest
import ".."
import "../SnowEngine.js" as Engine
import "../Flakes.js" as Flakes

Rectangle {
    id: scene
    width: 200
    height: 150
    color: "#203040"

    FlakeLayer { id: layer; count: 5; spare: 128; unit: 0.5 }

    TestCase {
        name: "FlakeLayer"
        when: windowShown

        function matches(engine) {
            const flakes = engine.flakes.concat(engine.blown)
            compare(layer.sprites.length, flakes.length)
            flakes.forEach((flake, i) => {
                const sprite = layer.sprites[i]
                compare(sprite.visible, flake !== null)
                if (!flake) return
                fuzzyCompare(sprite.x, flake.x * layer.unit, 1e-9)
                fuzzyCompare(sprite.y, flake.y * layer.unit, 1e-9)
                compare(sprite.width, Flakes.masks[flake.type][0].length * layer.unit)
                verify(String(sprite.source).endsWith("assets/flake" + flake.type + ".png"))
                compare(sprite.status, Image.Ready)
            })
        }

        function test_sprites_follow_every_flake_through_landings_and_gusts() {
            const engine = Engine.create(400, 300, 5)
            Engine.syncGeometry(engine, {workspace: 1, windows: [], surfaces: []}, 1, 15, 50)
            for (let i = 0; i < 300; ++i) {
                if (i === 50) { engine.wind = 2; engine.windClock = 100 }
                Engine.tick(engine, i < 200)
                layer.update(engine)
                if (i % 10 === 0) matches(engine)
            }
        }

        function test_changing_the_flake_count_keeps_sprites_in_step() {
            for (const count of [5, 9, 0, 3, 5]) {
                const engine = Engine.create(400, 300, count)
                engine.blown[1] = {type: 2, x: 30, y: 40, dx: 0, dy: 0, life: 9}
                layer.count = count
                layer.update(engine)
                matches(engine)
                Engine.clear(engine)
                layer.update(engine)
                matches(engine)
            }
        }

        function test_flakes_are_drawn_at_their_position() {
            layer.unit = 1
            const engine = Engine.create(200, 150, 5)
            engine.flakes.forEach((flake, i) => { flake.type = 0; flake.x = 20 * i + 10; flake.y = 60 })
            layer.update(engine)
            tryVerify(() => { const c = grabImage(scene); return c.green(10, 60) === 250 && c.green(90, 62) === 250 && c.green(11, 60) === 48 })
            layer.unit = 0.5
        }
    }
}
