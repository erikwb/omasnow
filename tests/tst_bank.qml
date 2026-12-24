import QtQuick
import QtTest
import ".."
import "../SnowEngine.js" as Engine

Rectangle {
    id: scene
    width: 120
    height: 80
    color: "#203040"
    property var snow: Engine.makePile({id: "test", x: 0, y: 60, width: 120}, 50)
    property int geometryRevision: 0

    SnowBank {
        id: bank
        pile: scene.snow
        unit: 1
        geometryRevision: scene.geometryRevision
    }

    SignalSpy { id: paints; target: bank; signalName: "painted" }

    SnowBanks { id: banks }

    TestCase {
        name: "SnowBank"
        when: windowShown
        function init() {
            scene.snow.x = 0
            scene.snow.y = 60
            scene.snow.pixels.fill(0)
            scene.snow.heights.fill(0)
            Engine.damageAll(scene.snow)
            bank.requestPaint()
            ++scene.geometryRevision
            banks.piles = []
        }

        function deposit() {
            Engine.stamp(scene.snow, 0, 10, 47)
            bank.requestPaint()
            tryComparePixel(10, 47, 250)
        }

        function tryComparePixel(x, y, green) {
            tryVerify(() => grabImage(bank).green(x, y) === green)
        }

        function test_bitmap_visible_at_bottom_of_bank() {
            deposit()
            const capture = grabImage(bank)
            compare(capture.alpha(10, 47), 255)
            compare(capture.red(10, 47), 255)
            compare(capture.green(10, 47), 250)
            compare(capture.green(11, 47), 48)
            compare(capture.green(11, 48), 250)
            compare(capture.green(10, 49), 250)
        }

        function matchesFullRepaint(message) {
            const actual = grabImage(bank)
            const count = paints.count
            bank.repaint()
            tryVerify(() => paints.count > count)
            const expected = grabImage(bank)
            for (let y = 0; y < actual.height; ++y)
                for (let x = 0; x < actual.width; ++x)
                    if (!Qt.colorEqual(actual.pixel(x, y), expected.pixel(x, y)))
                        fail(message + " differs at " + x + "," + y)
        }

        function test_partial_repaints_match_a_full_repaint() {
            const state = Engine.create(120, 80, 0)
            state.piles = [scene.snow]
            state.wind = 1
            wait(20)
            for (let round = 0; round < 25; ++round) {
                for (let i = 0; i < 6; ++i)
                    Engine.stamp(scene.snow, (round + i) % 7, Math.random() * 124 - 4, Math.random() * 54 - 4)
                state.blown.fill(null)
                for (let i = 0; i < 4; ++i) Engine.lift(state, scene.snow, Engine.randomInt(120), i)
                verify(scene.snow.damage.length < 64)
                verify(!bank.stale, "this must exercise a partial repaint")
                const count = paints.count
                bank.requestPaint()
                tryVerify(() => paints.count > count)
                matchesFullRepaint("round " + round)
            }
        }

        function test_moving_a_bank_repaints_only_when_the_bar_cutout_changes() {
            deposit()
            wait(20)
            paints.clear()
            scene.snow.x = 5
            ++scene.geometryRevision
            wait(50)
            compare(paints.count, 0)
            bank.monitorWidth = 120
            bank.monitorHeight = 80
            bank.reserved = [0, 58, 0, 0]
            tryCompare(paints, "count", 1)
            // The bank's top is at y=10, so the bar hides its first 48 rows.
            tryVerify(() => grabImage(bank).green(10, 47) === 48)
            compare(grabImage(bank).green(11, 48), 250)
            bank.reserved = []
            tryComparePixel(10, 47, 250)
        }

        function test_bank_position_tracks_mutated_geometry() {
            scene.snow.x = 20
            scene.snow.y = 70
            ++scene.geometryRevision
            compare(bank.x, 20)
            compare(bank.y, 20)
        }

        function test_entering_leaving_and_reordering_windows_preserves_bank_canvases() {
            const first = Engine.makePile({id: "first", x: 0, y: 30, width: 40}, 15)
            const second = Engine.makePile({id: "second", x: 40, y: 30, width: 40}, 15)
            const ground = Engine.makePile({id: "ground", x: 0, y: 80, width: 120, ground: true}, 50)
            banks.piles = [first, ground]
            const firstView = banks.views.first, groundView = banks.views.ground
            banks.piles = [second, first, ground]
            compare(banks.views.first, firstView)
            compare(banks.views.ground, groundView)
            const secondView = banks.views.second
            banks.piles = [ground, second, first]
            compare(banks.views.first, firstView)
            compare(banks.views.ground, groundView)
            compare(banks.views.second, secondView)
            banks.piles = [ground, first]
            compare(banks.views.first, firstView)
            compare(banks.views.ground, groundView)
            verify(banks.views.second === undefined)
            compare(banks.views.first.pile, first)
            compare(banks.views.ground.pile, ground)
        }

        function test_reused_banks_show_only_the_new_snow() {
            const pile = (id, width, column) => {
                const made = Engine.makePile({id: id, x: 0, y: 60, width: width}, 50)
                made.pixels.fill(0)
                for (let row = 40; row < 50; ++row) made.pixels[row * width + column] = 1
                return made
            }
            banks.piles = [pile("a", 120, 10)]
            tryVerify(() => grabImage(scene).green(10, 55) === 250)
            const count = banks.children.length
            for (const [id, width, column] of [["b", 120, 30], ["c", 80, 50], ["d", 120, 100]]) {
                banks.piles = []
                compare(grabImage(scene).green(10, 55), 48)
                banks.piles = [pile(id, width, column)]
                compare(banks.children.length, count, "a hidden bank must be reused")
                // The first frame must already be right, without the old snow.
                const frame = grabImage(scene)
                compare(frame.green(column, 55), 250, id)
                for (const other of [10, 30, 50, 100])
                    if (other !== column) compare(frame.green(other, 55), 48, id + " column " + other)
            }
        }
    }
}
