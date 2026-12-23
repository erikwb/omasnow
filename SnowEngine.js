.import "Flakes.js" as Flakes

// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Erik Bourget
// Vintage Xsnow movement parameters and bitmap snow deposits.
// Simulation runs in physical pixels at the original 50 ms cadence. The host
// translates to logical Wayland coordinates only when displaying the result.
function randomInt(n) { return Math.floor(Math.random() * Math.max(1, n)); }
function clamp(n, low, high) { return Math.max(low, Math.min(high, n)); }

function spawn(state, flake) {
    flake.type = randomInt(7);
    flake.x = randomInt(state.width - Flakes.masks[flake.type][0].length);
    flake.y = randomInt(state.height / 10);
    if (state.wind) {
        flake.x = state.direction > 0 ? randomInt(state.width / 3)
                                    : state.width - randomInt(state.width / 3);
        flake.y = randomInt(state.height);
    }
    // Keep the pool's speed mix steady across landings and screen exits.
    // Rerolling here replaces fast flakes more often, gradually filling the
    // pool with slow flakes and making sustained snowfall peter out.
    if (flake.dy === undefined) flake.dy = randomInt(11) + 1;
    flake.dx = randomInt(Math.floor(flake.dy / 4) + 1) * (Math.random() > 0.5 ? 1 : -1);
    return flake;
}

function create(width, height, count) {
    const state = {width: width, height: height, flakes: [], piles: [], windows: [],
                   blown: new Array(128).fill(null),
                   wind: 0, windClock: 600, direction: 1, dirty: true};
    for (let i = 0; i < count; ++i) state.flakes.push(spawn(state, {}));
    return state;
}

function makePile(surface, depth) {
    const width = Math.max(1, Math.round(surface.width));
    return {id: surface.id, x: Math.round(surface.x), y: Math.round(surface.y),
            width: width, depth: depth, pixels: new Uint8Array(width * depth),
            heights: new Uint16Array(width), ground: surface.ground === true, revision: 0,
            damage: [{left: 0, top: 0, right: width, bottom: depth}]};
}

function damageAll(pile) {
    pile.damage = [{left: 0, top: 0, right: pile.width, bottom: pile.depth}];
    ++pile.revision;
}

// Keep separate rectangles: one union of two distant flakes could span the
// whole bank. The view drains the list when it paints; collapse it if a hidden
// view is not painting.
function damage(pile, left, top, right, bottom) {
    if (pile.damage.length >= 64) damageAll(pile);
    else {
        pile.damage.push({left: Math.max(0, left), top: Math.max(0, top),
                          right: Math.min(pile.width, right), bottom: Math.min(pile.depth, bottom)});
        ++pile.revision;
    }
}

function stamp(pile, type, left, top) {
    const mask = Flakes.masks[type];
    let changed = false;
    for (let y = 0; y < mask.length; ++y) {
        const py = Math.round(top) + y;
        if (py < 0 || py >= pile.depth) continue;
        for (let x = 0; x < mask[y].length; ++x) {
            const px = Math.round(left) + x;
            if (px < 0 || px >= pile.width || mask[y][x] !== '.') continue;
            const index = py * pile.width + px;
            if (!pile.pixels[index]) changed = true;
            pile.pixels[index] = 1;
            pile.heights[px] = Math.max(pile.heights[px], pile.depth - py);
        }
    }
    if (changed) damage(pile, Math.round(left), Math.round(top),
                        Math.round(left) + mask[0].length, Math.round(top) + mask.length);
    return changed;
}

function syncGeometry(state, geometry, unit, windowDepth, groundDepth) {
    if (state.workspace !== geometry.workspace) state.blown.fill(null);
    state.workspace = geometry.workspace;
    const old = {};
    state.piles.forEach(pile => { old[pile.id] = pile; });
    const surfaces = (geometry.surfaces || []).map(surface => ({
        id: surface.id, x: surface.x / unit, y: surface.y / unit, width: surface.width / unit
    }));
    surfaces.push({id: 'ground:' + geometry.workspace, x: 0, y: state.height,
                   width: state.width, ground: true});
    state.piles = surfaces.map(surface => {
        const depth = surface.ground ? groundDepth : windowDepth;
        let pile = old[surface.id];
        if (!pile || pile.width !== Math.round(surface.width) || pile.depth !== depth) {
            pile = makePile(surface, depth);
            if (surface.ground && depth > 0) {
                // Xsnow paints a sparse eight-pixel base at startup.
                for (let y = 0; y < Math.min(depth, 8); ++y)
                    for (let i = 0; i < state.flakes.length; ++i)
                        stamp(pile, randomInt(7), randomInt(pile.width), depth - y);
            }
        }
        pile.x = Math.round(surface.x);
        pile.y = Math.round(surface.y);
        return pile;
    }).filter(pile => pile.depth > 0);
    state.windows = (geometry.windows || []).map(rect => ({
        x: rect.x / unit, y: rect.y / unit, width: rect.width / unit, height: rect.height / unit
    }));
    state.dirty = true;
}

function blocked(state, x, y) {
    return state.windows.some(rect => x >= rect.x && x < rect.x + rect.width
                             && y >= rect.y && y < rect.y + rect.height);
}

function land(state, flake, nextX, nextY) {
    const mask = Flakes.masks[flake.type];
    const center = nextX + Math.floor(mask[0].length / 2);
    const oldBottom = flake.y + mask.length;
    const newBottom = nextY + mask.length;
    let hit = null;
    let hitY = Infinity;
    const piles = state.piles;
    // Indexed loops here and in tick: for-of allocates on every step in Qt's
    // JavaScript engine, and this runs for every flake on every tick.
    for (let i = 0; i < piles.length; ++i) {
        const pile = piles[i], base = pile.y;
        // Most flakes are nowhere near a bank's rows.
        if (oldBottom > base + 2 || newBottom < base - pile.depth) continue;
        const column = Math.floor(center - pile.x);
        if (column < 0 || column >= pile.width) continue;
        const top = base - pile.heights[column];
        if (oldBottom > top + 2 || newBottom < top || top >= hitY) continue;
        if (blocked(state, center, top - 1)) continue;
        hit = pile;
        hitY = top;
    }
    if (!hit) return false;
    // Keep the actual flake silhouette in the bank instead of drawing a smooth
    // curve. Let it sink two pixels, like Xsnow's two-pixel catch-region growth.
    const top = hitY - mask.length + 2 - (hit.y - hit.depth);
    state.dirty = stamp(hit, flake.type, nextX - hit.x, top) || state.dirty;
    return true;
}

function lift(state, pile, column, type) {
    const slot = state.blown.indexOf(null);
    if (slot < 0 || !state.wind || !pile.heights[column]) return false;
    const mask = Flakes.masks[type];
    const crest = pile.y - pile.heights[column];
    if (blocked(state, pile.x + column, crest - 1)) return false;
    const left = Math.max(0, column - Math.floor(mask[0].length / 2));
    let removed = false, top = pile.depth, bottom = 0;
    // Peel the exposed skin, then recompute only the affected columns. Never
    // erase a covered bank or remove snow when the extra particle pool is full.
    for (let x = left; x < Math.min(pile.width, left + mask[0].length); ++x) {
        let row = pile.depth - pile.heights[x];
        if (row === pile.depth || blocked(state, pile.x + x, pile.y - pile.heights[x] - 1)) continue;
        for (let y = row; y < Math.min(pile.depth, row + 2); ++y) {
            const index = y * pile.width + x;
            if (!pile.pixels[index]) continue;
            pile.pixels[index] = 0;
            removed = true;
            top = Math.min(top, y);
            bottom = Math.max(bottom, y + 1);
        }
        while (row < pile.depth && !pile.pixels[row * pile.width + x]) ++row;
        pile.heights[x] = pile.depth - row;
    }
    if (!removed) return false;
    state.blown[slot] = {type: type, x: pile.x + left, y: crest - mask.length,
                         dx: state.direction * (3 + randomInt(6)), dy: -(2 + randomInt(4)), life: 600};
    damage(pile, left, top, left + mask[0].length, bottom);
    state.dirty = true;
    return true;
}

function updateBlown(state) {
    for (let i = 0; i < state.blown.length; ++i) {
        const flake = state.blown[i];
        if (!flake) continue;
        const target = state.wind ? state.direction * (state.wind === 2 ? 12 : 6) : 0;
        flake.dx += clamp(target - flake.dx, -0.5, 0.5);
        flake.dy = Math.min(11, flake.dy + 0.35);
        const x = flake.x + flake.dx, y = flake.y + flake.dy;
        if (--flake.life <= 0 || y >= state.height || x < -8 || x > state.width
            || (flake.dy > 0 && land(state, flake, x, y))) {
            state.blown[i] = null;
        } else {
            flake.x = x;
            flake.y = y;
        }
    }
}

function blowSnow(state) {
    if (!state.wind || !state.piles.length) return;
    // Fixed work per frame, independent of bank width and normal flake count.
    for (let i = 0; i < (state.wind === 2 ? 4 : 1); ++i) {
        if (state.blown.indexOf(null) < 0) break;
        const pile = state.piles[randomInt(state.piles.length)];
        lift(state, pile, randomInt(pile.width), randomInt(7));
    }
}

function tick(state, windEnabled) {
    if (!windEnabled) {
        state.wind = 0;
        state.windClock = 600;
    } else if (--state.windClock <= 0) {
        if (state.wind === 0) {
            state.wind = 2;
            state.direction = Math.random() > 0.5 ? 1 : -1;
            state.windClock = 20 * (randomInt(5) + 1);
        } else if (state.wind === 2) {
            state.wind = 1;
            state.windClock = 20 * (randomInt(3) + 1);
        } else {
            state.wind = 0;
            state.windClock = 600;
        }
    }
    const flakes = state.flakes, wind = state.wind, direction = state.direction;
    const width = state.width, height = state.height, random = Math.random, floor = Math.floor;
    for (let i = 0; i < flakes.length; ++i) {
        const flake = flakes[i];
        let dx = flake.dx;
        if (wind) {
            const change = wind === 2 ? floor(random() * 20) : floor(random() * 4) - 1;
            dx = ((dx < 0 ? -dx : dx) + change) * direction;
            dx = dx > 50 ? 50 : dx < -50 ? -50 : dx;
        }
        const x = flake.x + dx, y = flake.y + flake.dy;
        if (y >= height || x < -8 || x > width || land(state, flake, x, y)) {
            spawn(state, flake);
            continue;
        }
        const step = floor(random() * 3);
        dx = random() > 0.5 ? dx + step : dx - step;
        if (!wind) dx = dx > 2 ? 2 : dx < -2 ? -2 : dx;
        flake.x = x;
        flake.y = y;
        flake.dx = dx;
    }
    updateBlown(state);
    blowSnow(state);
}

function clear(state) {
    state.piles.forEach(pile => { pile.pixels.fill(0); pile.heights.fill(0); damageAll(pile); });
    state.blown.fill(null);
    state.dirty = true;
}
