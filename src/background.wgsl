#import bevy_sprite::mesh2d_vertex_output::VertexOutput

struct BgParams {
    time: f32,
    style: f32,
    intensity: f32,
    speed: f32,
    aspect: f32,
    scroll: f32,
    pad0: f32,
    pad1: f32,
    color_a: vec4<f32>,
    color_b: vec4<f32>,
    color_c: vec4<f32>,
    // PS2 style: orb / trail points (x, y, trail width, orb size), 16 per orb; bounding boxes.
    orbs: array<vec4<f32>, 112>,
    orb_box: array<vec4<f32>, 7>,
};

@group(2) @binding(0) var<uniform> p: BgParams;

fn p_aspect() -> f32 {
    return p.aspect;
}

fn p_scroll() -> f32 {
    return p.scroll;
}

fn hash21(q: vec2<f32>) -> f32 {
    var v = fract(q * vec2<f32>(123.34, 456.21));
    v += dot(v, v + 45.32);
    return fract(v.x * v.y);
}

fn vnoise(q: vec2<f32>) -> f32 {
    let i = floor(q);
    let f = fract(q);
    let u = f * f * (3.0 - 2.0 * f);
    let a = hash21(i);
    let b = hash21(i + vec2<f32>(1.0, 0.0));
    let c = hash21(i + vec2<f32>(0.0, 1.0));
    let d = hash21(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn fbm(q_in: vec2<f32>) -> f32 {
    var q = q_in;
    var amp = 0.5;
    var sum = 0.0;
    for (var i = 0; i < 5; i++) {
        sum += amp * vnoise(q);
        q = q * 2.03 + vec2<f32>(17.1, 9.2);
        amp *= 0.5;
    }
    return sum;
}

fn stars(q: vec2<f32>, scale: f32, density: f32, t: f32) -> f32 {
    let sq = q * scale;
    let h = hash21(floor(sq));
    let off = vec2<f32>(hash21(floor(sq) + 3.1), hash21(floor(sq) + 7.7)) - 0.5;
    let d = length(fract(sq) - 0.5 - off * 0.6);
    return step(1.0 - density, h) * smoothstep(0.18, 0.0, d) * (0.55 + 0.45 * sin(t * (2.0 + h * 5.0) + h * 60.0));
}

// Northern lights over a dark ridge: several tall curtains with a sharp bright lower edge
// fading upwards, fine vertical rays drifting through them, brightness pulses running along the
// folds, the cover's colour at the base turning to its accent higher up.
fn aurora(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let q = vec2<f32>(uv.x * p.aspect + p.scroll * 0.06, uv.y);
    var col = mix(p.color_a.rgb * 0.45, p.color_a.rgb * 0.06, smoothstep(0.1, 0.9, uv.y));
    var light = vec3<f32>(0.0);
    for (var i = 0; i < 4; i++) {
        let fi = f32(i);
        // The curtain's foot, folding as it drifts.
        let xw = q.x * (0.7 + fi * 0.15) + t * (0.12 + fi * 0.05);
        let fold = fbm(vec2<f32>(xw * 1.4, fi * 4.1 + t * 0.15));
        // Low on the sky (just above the ridge), reaching most of the way to the top.
        let base = 0.3 + fi * 0.06 + 0.1 * sin(xw * 1.7 + fi * 2.3 + t * 0.35) + (fold - 0.5) * 0.3;
        let h = uv.y - base;
        // Sharp lower edge, long fade upwards (taller for the farther curtains).
        let body = smoothstep(-0.01, 0.003, h) * exp(-max(h, 0.0) * (4.2 - fi * 0.6));
        // Rays: thin vertical streaks that follow the folds and shimmer.
        let rx = xw * 38.0 + fold * 6.0;
        let ray = pow(vnoise(vec2<f32>(rx, t * 0.8 + fi * 9.0)), 2.5) * 2.0 + 0.12;
        // Brightness pulses running along the curtain.
        let pulse = 0.55 + 0.45 * sin(xw * 6.0 - t * 2.2 + fi * 1.7) * sin(xw * 2.3 + t * 0.9);
        let tint = mix(p.color_b.rgb, p.color_c.rgb, smoothstep(0.0, 0.45, h) * 0.85 + fi * 0.05);
        let edge = exp(-abs(h) * 120.0) * 0.6;
        light += tint * (body * ray * pulse + edge * pulse) * (0.75 - fi * 0.12);
    }
    // A soft glow over the whole display, and the stars dimmed behind the bright parts.
    col = col * (1.0 - clamp(length(light), 0.0, 0.7)) + light + p.color_b.rgb * 0.025 * smoothstep(0.3, 0.6, uv.y);
    // A dark ridge along the bottom.
    let ridge = 0.16 + 0.07 * fbm(vec2<f32>(q.x * 1.6 + 3.0, 1.0)) + 0.025 * fbm(vec2<f32>(q.x * 7.0, 4.0));
    let land = smoothstep(ridge + 0.003, ridge - 0.003, uv.y);
    col = mix(col, p.color_a.rgb * 0.12 + light * 0.05, land);
    return col;
}

// Voronoi distances (nearest, second, third) to scattered points.
fn worley3(q: vec2<f32>) -> vec3<f32> {
    let i = floor(q);
    let f = fract(q);
    var d = vec3<f32>(9.0);
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let g = vec2<f32>(f32(x), f32(y));
            let o = vec2<f32>(hash21(i + g), hash21(i + g + 19.19));
            let r = length(g + o - f);
            if (r < d.x) {
                d = vec3<f32>(r, d.x, d.y);
            } else if (r < d.y) {
                d = vec3<f32>(d.x, r, d.y);
            } else if (r < d.z) {
                d.z = r;
            }
        }
    }
    return d;
}

// The cosmic web: glowing filaments between voids, bright galaxy clusters where they meet, and
// star dust along them, slowly drifting, in the cover's colours.
fn galactic(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let q0 = vec2<f32>(uv.x * p.aspect + p.scroll * 0.03, uv.y);
    var col = p.color_a.rgb * 0.06;
    var web = 0.0;
    var nodes = 0.0;
    for (var i = 0; i < 2; i++) {
        let fi = f32(i);
        let sc = 4.5 + fi * 6.0;
        // Warped so the filaments wander instead of running straight.
        let w1 = vec2<f32>(fbm(q0 * 1.3 + vec2<f32>(t * 0.16, fi * 5.0)), fbm(q0 * 1.3 + vec2<f32>(7.0 + fi, t * 0.13))) - 0.5;
        let w2 = vec2<f32>(fbm(q0 * 4.0 + w1 * 2.0 + vec2<f32>(3.3, t * 0.2)), fbm(q0 * 4.0 + w1 * 2.0 + vec2<f32>(8.8, -t * 0.17))) - 0.5;
        let q = q0 * sc + w1 * (3.2 - fi * 1.2) + w2 * 0.9 + vec2<f32>(t * 0.02, -t * 0.015) * (1.0 + fi);
        let d = worley3(q);
        let edge = d.y - d.x;
        let strength = (1.0 - fi * 0.45);
        // Large-scale density: many filaments fade away entirely, leaving dark voids.
        let clumps = smoothstep(0.38, 0.72, fbm(q0 * (1.6 + fi) + vec2<f32>(11.0 + fi * 3.0, t * 0.01)));
        let bead = 0.5 + 0.8 * vnoise(q * 6.0);
        web += (exp(-edge * 60.0) * 1.1 * bead + exp(-edge * 12.0) * 0.18) * strength * clumps;
        // Where three cells meet: a cluster.
        nodes += exp(-(d.z - d.x) * 40.0) * strength * smoothstep(0.35, 0.7, fbm(q0 * (1.6 + fi) + vec2<f32>(11.0 + fi * 3.0, t * 0.01)));
    }
    let fil = mix(p.color_b.rgb, p.color_c.rgb, smoothstep(0.3, 1.2, web));
    col += fil * web * 0.38;
    col += mix(p.color_c.rgb, vec3<f32>(1.0), 0.45) * nodes * 0.9;
    // Stars crowding along the filaments (several sizes), and a sprinkling across the voids.
    let along = clamp(web, 0.0, 1.0);
    // Thickest right on the filaments, so the web reads as rivers of stars.
    let core = clamp(web * 1.6, 0.0, 1.0);
    var dust = stars(q0, 75.0, 0.02 + core * 0.55, t) * 1.5;
    dust += stars(q0 + 1.3, 130.0, 0.03 + core * 0.75, t * 1.2) * 1.2;
    dust += stars(q0 + 4.1, 220.0, 0.04 + core * 0.9, t * 0.8) * 0.9;
    let star_col = mix(vec3<f32>(1.0), mix(p.color_b.rgb, p.color_c.rgb, 0.5) * 1.6, 0.35);
    col += star_col * dust * (0.7 + along);
    col += vec3<f32>(stars(q0 + 2.7, 70.0, 0.02, t)) * 0.8;
    // Faint nebulous glow over the densest regions.
    col += p.color_b.rgb * smoothstep(0.35, 0.9, fbm(q0 * 1.3 + t * 0.01)) * 0.12;
    return col;
}

fn waves(uv: vec2<f32>, t: f32) -> vec3<f32> {
    var col = mix(p.color_a.rgb * 0.5, p.color_a.rgb, uv.y);
    let x = uv.x * p.aspect + p.scroll * 0.08;
    for (var i = 0; i < 5; i++) {
        let fi = f32(i);
        let y = 0.25 + fi * 0.11 + 0.06 * sin(x * (1.6 + fi * 0.35) + t * (1.0 + fi * 0.2)) + 0.03 * sin(x * 4.3 - t * 1.3 + fi);
        let d = uv.y - y;
        let line = smoothstep(0.02, 0.0, abs(d));
        let fill = smoothstep(0.0, -0.5, d) * 0.06;
        let tint = mix(p.color_b.rgb, p.color_c.rgb, fi / 4.0);
        col += tint * (line * 0.65 + fill);
    }
    return col;
}

fn nebula(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let q = vec2<f32>(uv.x * p.aspect + p.scroll * 0.05, uv.y) * 2.2;
    let w1 = fbm(q + vec2<f32>(t * 0.5, -t * 0.3));
    let w2 = fbm(q + vec2<f32>(w1 * 2.2, w1 * 1.7) + vec2<f32>(-t * 0.4, t * 0.2));
    var col = mix(p.color_a.rgb, p.color_b.rgb, smoothstep(0.25, 0.85, w2));
    col = mix(col, p.color_c.rgb, smoothstep(0.55, 1.0, w1) * 0.7);
    // stars
    let sq = vec2<f32>(uv.x * p.aspect, uv.y) * 90.0;
    let h = hash21(floor(sq));
    let star = step(0.985, h) * (0.5 + 0.5 * sin(t * 3.0 + h * 40.0)) * smoothstep(0.5, 0.0, length(fract(sq) - 0.5));
    return col * 0.8 + vec3<f32>(star);
}

fn gradient(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let c = vec2<f32>(0.5 + 0.2 * sin(t * 0.7), 0.5 + 0.15 * cos(t * 0.5));
    let d = length((uv - c) * vec2<f32>(p.aspect, 1.0));
    var col = mix(p.color_b.rgb * 0.8, p.color_a.rgb, smoothstep(0.0, 1.1, d));
    col = mix(col, p.color_c.rgb * 0.5, smoothstep(0.7, 1.6, d + uv.y * 0.3));
    return col;
}

// Turns a colour round the colour wheel by `a` radians (a rotation about the grey axis), which
// changes smoothly as the colour blends, unlike picking out its hue.
fn hue_turn(c: vec3<f32>, a: f32) -> vec3<f32> {
    let k = vec3<f32>(0.57735);
    let ca = cos(a);
    return c * ca + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - ca);
}

// Brightest channel at 1 (keeps the hue), then `sat` of the way from grey to it.
fn vivid(c: vec3<f32>, sat: f32) -> vec3<f32> {
    let m = max(max(c.r, c.g), max(c.b, 1e-3));
    let v = c / m;
    let grey = vec3<f32>(dot(v, vec3<f32>(0.299, 0.587, 0.114)));
    return mix(grey, v, sat);
}

// Outrun: a dusk sky over a glowing grid that rolls towards you (and slides sideways as you
// browse). Two colour sets from the selected game: its own colour for the grid near you, and
// a neighbouring shade of it for the horizon, the far grid and the sky, so the whole scene takes
// on the game's colour. The sky and ground are softer than the grid.
fn synthwave(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let horizon = 0.5;
    let x = (uv.x - 0.5) * p.aspect;
    let base = vivid(max(p.color_b.rgb, vec3<f32>(0.0)), 1.0);
    let other = clamp(hue_turn(base, -0.8), vec3<f32>(0.0), vec3<f32>(1.0));
    let near = vivid(base, 1.0);
    let farc = vivid(other, 0.95);
    let haze = vivid(hue_turn(other, 0.2), 0.75);
    var col: vec3<f32>;
    if (uv.y >= horizon) {
        // Sky: a deep, soft shade of the game's colour overhead, the second colour glowing at
        // the horizon, with a few stars.
        let h = (uv.y - horizon) / (1.0 - horizon);
        // (Linear colour: small values are already dark on screen; the sky is near black.)
        let mid = vivid(hue_turn(base, -0.3), 0.75) * 0.07;
        let top = vivid(base, 0.8) * 0.014;
        col = mix(haze * 0.32, mid, smoothstep(0.0, 0.18, h));
        col = mix(col, top, smoothstep(0.25, 0.9, h));
        let sq = vec2<f32>(x, uv.y) * 70.0;
        let s = hash21(floor(sq));
        col += vec3<f32>(step(0.992, s) * smoothstep(0.45, 0.0, length(fract(sq) - 0.5)) * smoothstep(0.3, 0.8, h) * (0.6 + 0.4 * sin(t * 4.0 + s * 50.0)));
    } else {
        // Floor: a grid in perspective, lines fading into the haze at the horizon.
        let below = horizon - uv.y;
        let z = 0.32 / max(below, 0.002);
        // About a dozen columns across the screen near you, rows rolling in from the horizon.
        let wx = x * z * 7.0 + p.scroll * 0.6;
        let wz = z * 7.0 + t * 3.0;
        let gx = abs(fract(wx) - 0.5) / max(fwidth(wx), 1e-4);
        let gz = abs(fract(wz) - 0.5) / max(fwidth(wz), 1e-4);
        let g = min(gx, gz);
        // A solid core about six pixels wide, with a wide glow round it.
        let line = 1.0 - smoothstep(2.4, 4.2, g);
        let glow = exp(-g * 0.45) * 0.18;
        let far = smoothstep(0.0, 0.2, below);
        let ground = vivid(base, 0.75) * 0.012;
        col = mix(haze * 0.12, ground, smoothstep(0.0, 0.08, below));
        // The core is drawn in the colour itself (not added on), so it stays rich instead of
        // blowing out to white; only the glow adds light.
        let lc = mix(farc, near, smoothstep(0.05, 0.45, below));
        col += lc * glow * (0.4 + 0.6 * far);
        col = mix(col, lc * (0.3 + 0.32 * far), line);
    }
    // A bright line along the horizon.
    col += haze * 0.45 * exp(-abs(uv.y - horizon) * 160.0);
    return col;
}

fn srgb_lin(c: vec3<f32>) -> vec3<f32> {
    return pow(max(c, vec3<f32>(0.0)), vec3<f32>(2.2));
}

// PS2 system menu, after the recreation at imsaud.me: a black screen with 7 glowing orbs (white
// core, white / cyan / blue glow, screen-blended) circling in a plane that tumbles with the clock,
// each drawing a continuous trail. Their positions are worked out once a frame on the CPU
// (`ps2_orbs` in background.rs); here each pixel only measures its distance to them.
fn ps2(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let design_w = 2560.0;
    let design_h = design_w / p_aspect();
    let px = vec2<f32>(uv.x * design_w, (1.0 - uv.y) * design_h);
    // Glow colours: cyan and blue, or the selected game's colours when they are followed.
    let follow = clamp(p.pad1, 0.0, 1.0);
    let main_c = vivid(max(p.color_b.rgb, vec3<f32>(0.0)), 1.0);
    let cyan_c = mix(vec3<f32>(0.0, 0.8, 1.0), main_c, follow);
    let blue_c = mix(vec3<f32>(0.0, 0.62, 1.0), clamp(hue_turn(main_c, 0.35), vec3<f32>(0.0), vec3<f32>(1.0)), follow);
    let trail_c = mix(vec3<f32>(0.0, 0.85, 1.0), main_c, follow);
    var keep = vec3<f32>(1.0);
    for (var i = 0; i < 7; i++) {
        // Nowhere near this orb or its trail: nothing to add.
        let bb = p.orb_box[i];
        if (px.x < bb.x || px.y < bb.y || px.x > bb.z || px.y > bb.w) {
            continue;
        }
        let base = i * 16;
        // The trail: segments joining the points, narrowing and fading along it.
        var tr = 0.0;
        for (var j = 1; j < 16; j++) {
            let a0 = p.orbs[base + j - 1];
            let a1 = p.orbs[base + j];
            let seg = a1.xy - a0.xy;
            let h = clamp(dot(px - a0.xy, seg) / max(dot(seg, seg), 1e-4), 0.0, 1.0);
            let d = length(px - a0.xy - seg * h);
            let kk = mix(a0.z, a1.z, h);
            let fade = 1.0 - (f32(j - 1) + h) / 16.0;
            tr = max(tr, (1.0 - smoothstep(0.0, 16.0 * kk, d)) * fade * 0.55);
        }
        keep *= vec3<f32>(1.0) - trail_c * tr;
        // The orb: box-shadow 0 0 10px 4px #fff, 0 0 20px 10px #0cf, 0 0 40px 15px #05f on an
        // 8 px dot (the outer glow pulled towards cyan).
        let o = p.orbs[base];
        let k = o.w;
        let d = length(px - o.xy);
        let core = 1.0 - smoothstep(3.0 * k, 4.0 * k, d);
        let white = max(core, 1.0 - smoothstep(3.0 * k, 13.0 * k, d));
        let cyan = 1.0 - smoothstep(4.0 * k, 24.0 * k, d);
        let blue = 1.0 - smoothstep(0.0, 39.0 * k, d);
        keep *= vec3<f32>(1.0) - blue_c * blue;
        keep *= vec3<f32>(1.0) - cyan_c * cyan;
        keep *= vec3<f32>(1.0) - vec3<f32>(1.0) * white;
    }
    return srgb_lin(vec3<f32>(1.0) - keep);
}

// Original Xbox dashboard: very dark green, faint drifting and whirling smoke, glowing waves sweeping across, a
// soft glow in the middle, and a dense, bright green diamond lattice, warped like a dome, cutting
// through it all.
fn xbox(uv: vec2<f32>, t: f32) -> vec3<f32> {
    var q = (uv - vec2<f32>(0.5)) * 2.0;
    q.x *= p_aspect();
    let r = length(q * vec2<f32>(0.5, 0.58));
    // Screen-space colours, made linear at the end.
    // Very dark green behind the lattice.
    var col = mix(vec3<f32>(0.035, 0.1, 0.02), vec3<f32>(0.008, 0.03, 0.006), smoothstep(0.0, 0.95, r));
    // Smoke.
    let sq = q * 0.5;
    let sm = fbm(sq * 2.2 + vec2<f32>(t * 0.05, -t * 0.03) + fbm(sq * 1.5 - t * 0.02) * 1.5);
    col += vec3<f32>(0.04, 0.13, 0.02) * smoothstep(0.35, 0.95, sm) * 0.8;
    // A slight whirl of smoke turning round the middle (twisting more towards the centre).
    let wr = length(sq);
    let wa = t * 0.12 + 1.6 / (wr + 0.35);
    let wq = vec2<f32>(sq.x * cos(wa) - sq.y * sin(wa), sq.x * sin(wa) + sq.y * cos(wa));
    let whirl = fbm(wq * 2.6 + vec2<f32>(0.0, t * 0.04));
    col += vec3<f32>(0.06, 0.2, 0.035) * smoothstep(0.45, 0.95, whirl) * smoothstep(1.3, 0.15, wr) * 0.9;
    // Waves: glowing curves sweeping across the screen.
    let x = q.x * 0.5 + p_scroll() * 0.01;
    for (var i = 0; i < 4; i++) {
        let fi = f32(i);
        let yy = 0.5 + 0.28 * sin(x * (1.3 + fi * 0.35) + t * (0.25 + fi * 0.07) + fi * 1.9) + 0.08 * sin(x * 3.1 - t * 0.4 + fi);
        let d = abs(uv.y - yy);
        let pulse = 0.6 + 0.4 * sin(x * 4.0 - t * 1.6 + fi * 2.0);
        col += vec3<f32>(0.3, 0.85, 0.2) * (exp(-d * 260.0) * 0.6 + exp(-d * 38.0) * 0.08) * pulse;
    }
    // A soft glow in the middle.
    col += vec3<f32>(0.08, 0.22, 0.04) * exp(-r * 4.0) * (0.85 + 0.15 * sin(t * 1.2)) * 0.5;
    // The diamond lattice, centred and warped like a dome (bulging towards you in the middle),
    // drawn over everything.
    let rr = length(q * 0.5);
    let dome = q * 0.5 * (1.0 + 0.55 * rr * rr) / (1.0 + 0.25 * rr);
    // Diamonds stretched tall (the vertical squeezed into the lines), and denser.
    let lu = (dome.x * 19.0 + dome.y * 9.5) + t * 0.03;
    let lv = (dome.x * 19.0 - dome.y * 9.5) - t * 0.03;
    let gu = abs(fract(lu) - 0.5) / max(fwidth(lu), 1e-4);
    let gv = abs(fract(lv) - 0.5) / max(fwidth(lv), 1e-4);
    let g = min(gu, gv);
    let lattice = 1.0 - smoothstep(1.0, 2.2, g);
    // Bright green lines with a faint glow, brightest in the middle.
    let lit = vec3<f32>(0.22, 0.62, 0.12) * (1.0 - 0.35 * smoothstep(0.2, 1.1, r));
    // Bloom: a soft glow spreading from the lines.
    col += lit * (exp(-g * 0.3) * 0.18 + exp(-g * 0.08) * 0.05);
    col = mix(col, lit, lattice * 0.9);

    // A large circle of hexagon lattice round the middle, curved like the front of a sphere.
    let cq = q * 0.5;
    let cr = length(cq);
    let disc_r = 0.62;
    if (cr < disc_r * 1.08) {
        let z = sqrt(max(disc_r * disc_r - cr * cr, 0.0));
        let sph = cq / (z + disc_r * 0.6) * 1.4;
        let spin = t * 0.05;
        let sp = vec2<f32>(sph.x * cos(spin) - sph.y * sin(spin), sph.x * sin(spin) + sph.y * cos(spin));
        let hq = sp * 7.0;
        let hs = vec2<f32>(1.0, 1.7320508);
        let ha = hq - hs * floor(hq / hs + 0.5);
        let hb = (hq - hs * 0.5) - hs * floor((hq - hs * 0.5) / hs + 0.5);
        let hg = select(hb, ha, dot(ha, ha) < dot(hb, hb));
        // Distance to the cell's centre in hexagon terms (0.5 on its edge).
        let hd = max(dot(abs(hg), vec2<f32>(0.5, 0.8660254)), abs(hg.x));
        let edge_px = max(fwidth(hd), 1e-4);
        let hex_line = 1.0 - smoothstep(edge_px * 0.6, edge_px * 2.4, 0.5 - hd);
        // Brighter towards the rim (the sphere's edge), fading out at it.
        let rim = smoothstep(0.0, disc_r, cr);
        let fade = 1.0 - smoothstep(disc_r * 0.92, disc_r * 1.06, cr);
        let hex_col = vec3<f32>(0.25, 0.75, 0.15) * (0.45 + 0.55 * rim);
        // Darken what is behind it, so the hexagons read clearly over the diamonds.
        col = mix(col, vec3<f32>(0.01, 0.035, 0.008), fade * 0.82);
        col = mix(col, hex_col, hex_line * fade * 0.85);
        // Bloom round the hexagon lines.
        let hex_dist = (0.5 - hd) / edge_px;
        col += hex_col * (exp(-max(hex_dist, 0.0) * 0.3) * 0.2 + exp(-max(hex_dist, 0.0) * 0.08) * 0.05) * fade;
        // A thin bright ring round its edge.
        col += vec3<f32>(0.3, 0.85, 0.2) * exp(-abs(cr - disc_r) * 140.0) * 0.6;
    }

    // The pulsing green blob in the middle: a wobbling, organic edge, a bright yellow-green core.
    let ba = atan2(cq.y, cq.x);
    // The blob's own, quicker clock.
    let bt = t * 1.5;
    let pulse = 0.5 + 0.5 * sin(bt * 1.6);
    let wob = 0.03 * sin(ba * 3.0 + bt * 1.3) + 0.02 * sin(ba * 5.0 - bt * 1.9) + 0.025 * (fbm(vec2<f32>(ba * 1.2, bt * 0.4)) - 0.5);
    let blob_r = 0.2 + 0.015 * pulse + wob;
    let inside = 1.0 - smoothstep(blob_r - 0.012, blob_r + 0.012, cr);
    let depth = clamp(1.0 - cr / blob_r, 0.0, 1.0);
    let swirl = fbm(cq * 9.0 + vec2<f32>(bt * 0.3, -bt * 0.25));
    let blob_col = mix(vec3<f32>(0.2, 0.6, 0.08), vec3<f32>(0.85, 1.0, 0.35), depth * depth * (0.7 + 0.3 * pulse)) * (0.75 + 0.35 * swirl);
    col = mix(col, blob_col, inside * 0.92);
    // Its glow.
    col += vec3<f32>(0.3, 0.9, 0.15) * exp(-max(cr - blob_r, 0.0) * 14.0) * (0.25 + 0.2 * pulse) * (1.0 - inside);
    // Following the game's colours: turn the whole scene from green to the game's hue (by how
    // colourful the game's colour is, so grey covers keep the green).
    let game = max(p.color_b.rgb, vec3<f32>(0.0));
    let green_h = atan2(1.7320508 * (0.85 - 0.2), 2.0 * 0.3 - 0.85 - 0.2);
    let game_h = atan2(1.7320508 * (game.g - game.b), 2.0 * game.r - game.g - game.b);
    let mx = max(max(game.r, game.g), max(game.b, 1e-4));
    let sat = (mx - min(min(game.r, game.g), game.b)) / mx;
    let amount = clamp(p.pad1, 0.0, 1.0) * smoothstep(0.08, 0.3, sat);
    col = max(hue_turn(col, (game_h - green_h) * amount), vec3<f32>(0.0));
    return srgb_lin(col);
}

// Pixel art: a side-on 2D sandbox world at sunset, on a chunky pixel grid (180 rows tall).
// A banded sunset sky (turned to the selected game's hue when the colours follow the cover),
// a low sun, three layers of clouds rolling and changing shape, silhouetted mountains, hills
// and a far forest, then the ground: tall trees bending in the wind gusts, bushes, waving
// grass and flowers over tiled dirt and stone. Leaves blow across, birds fly over and
// fireflies come out. Everything scrolls at its own speed (and further as you browse).
// Colours here are sRGB, converted at the end.
const PX_ROWS: f32 = 180.0;

// Ground height (in pixel rows) of a layer at world column `wx`.
fn px_ground(wx: f32, base: f32, amp: f32, scale: f32, seed: f32) -> f32 {
    let n = vnoise(vec2<f32>(wx / scale, seed)) - 0.5 + 0.4 * (vnoise(vec2<f32>(wx / (scale * 0.35), seed + 5.0)) - 0.5);
    return floor(base + amp * n);
}

// Wind at world column `x`: a steady breeze plus gusts that roll across from the left.
fn px_wind(x: f32, t: f32) -> f32 {
    let gust = smoothstep(0.45, 0.85, vnoise(vec2<f32>(x * 0.02 - t * 0.5, 3.0)));
    return 0.45 + 0.2 * sin(t * 0.7) + 1.3 * gust + 0.25 * gust * sin(t * 6.0 + x * 0.3);
}

// The sunset's colours turned to the game's hue (when following the cover).
fn px_tint(c: vec3<f32>, turn: f32) -> vec3<f32> {
    return clamp(hue_turn(c, turn), vec3<f32>(0.0), vec3<f32>(1.0));
}

// A silhouette layer with round trees on top (the far forest). w = 1 where it covers, 2 on its top edge.
fn px_far_forest(cell: vec2<f32>, off: f32, t: f32) -> f32 {
    let wx = cell.x + floor(off);
    let g = px_ground(wx, 70.0, 16.0, 28.0, 2.0);
    if (cell.y < g) {
        return select(1.0, 2.0, cell.y >= g - 1.0);
    }
    for (var j = -1; j <= 1; j++) {
        let b = floor(wx / 9.0) + f32(j);
        let hb = hash21(vec2<f32>(b, 2.0));
        let cx = b * 9.0 + 2.0 + floor(fract(hb * 7.3) * 5.0);
        let gc = px_ground(cx, 70.0, 16.0, 28.0, 2.0);
        let th = 4.0 + floor(fract(hb * 13.7) * 9.0);
        if (wx == cx && cell.y < gc + th) {
            return 1.0;
        }
        let r = 3.0 + fract(hb * 3.1) * 2.5;
        let sway = floor(px_wind(cx, t) * 0.8 + 0.5);
        let d = vec2<f32>(wx + 0.5, cell.y + 0.5) - vec2<f32>(cx + 0.5 + sway, gc + th + r * 0.5);
        let l = length(d * vec2<f32>(1.0, 1.2));
        if (l < r) {
            return select(1.0, 2.0, l > r - 1.0 && d.y > 0.0);
        }
    }
    return 0.0;
}

fn px_cloud(cell: vec2<f32>, off: f32, t: f32, stretch: vec2<f32>, seed: f32) -> f32 {
    let c = (cell + vec2<f32>(floor(off), 0.0)) / PX_ROWS;
    // Drifting through the noise slowly too, so the clouds change shape as they go.
    return fbm(vec2<f32>(c.x * stretch.x + seed, c.y * stretch.y + t * 0.02)) + 0.3 * (c.y - 0.6);
}

// One tall tree's pixel (colour, w = 1 where it covers), in ground coordinates.
fn px_tree(gx: f32, y: f32, t: f32, sun_side: f32) -> vec4<f32> {
    for (var j = -1; j <= 1; j++) {
        let b = floor(gx / 18.0) + f32(j);
        let hb = hash21(vec2<f32>(b, 5.0));
        if (hb < 0.4) {
            continue;
        }
        let cx = b * 18.0 + 4.0 + floor(fract(hb * 7.3) * 10.0);
        let gc = px_ground(cx, 30.0, 10.0, 26.0, 4.0);
        let th = 22.0 + floor(fract(hb * 13.7) * 22.0);
        let w = px_wind(cx, t);
        // The trunk bends more towards the top.
        let rel = clamp((y - gc) / th, 0.0, 1.0);
        let off = floor(w * 2.2 * rel * rel + 0.5);
        let tx = gx - cx - off;
        if (y >= gc - 1.0 && y < gc + th) {
            if (tx >= 0.0 && tx <= 2.0) {
                var bark = select(select(vec3<f32>(0.42, 0.27, 0.16), vec3<f32>(0.33, 0.2, 0.12), tx == 1.0), vec3<f32>(0.24, 0.14, 0.08), tx == 2.0);
                if (hash21(vec2<f32>(b * 3.0 + tx, floor(y / 3.0))) > 0.8) {
                    bark *= 0.75;
                }
                return vec4<f32>(bark, 1.0);
            }
            // Roots spreading at the foot.
            if (y <= gc && (tx == -1.0 || tx == 3.0)) {
                return vec4<f32>(0.3, 0.18, 0.1, 1.0);
            }
        }
        // Little leafy branches off the trunk, on alternate sides.
        for (var k = 0; k < 2; k++) {
            let by = gc + floor(th * (0.4 + 0.22 * f32(k)));
            let side = select(-1.0, 1.0, fract(hb * 11.0 + f32(k) * 0.5) > 0.5);
            let bo = floor(w * 2.2 * ((by - gc) / th) * ((by - gc) / th) + 0.5);
            let bx = cx + bo + 1.0 + side * 3.0;
            if (y == by && (gx - bx) * side <= 0.0 && (gx - cx - bo - 1.0) * side > 0.0) {
                return vec4<f32>(0.33, 0.2, 0.12, 1.0);
            }
            let flick = floor(sin(t * 4.0 + hb * 9.0 + f32(k)) * w * 0.6 + 0.5);
            let d = vec2<f32>(gx + 0.5 - (bx + side * 1.5 + flick), y + 0.5 - (by + 1.0));
            if (length(d) < 2.6) {
                return vec4<f32>(select(vec3<f32>(0.16, 0.42, 0.14), vec3<f32>(0.4, 0.62, 0.18), d.x * sun_side > 0.5), 1.0);
            }
        }
        // The crown: three lobes, swaying with the wind and fluttering at the edges.
        let top_off = floor(w * 2.2 + 0.5);
        let sway = floor(w * 1.5 + sin(t * 2.3 + hb * 20.0) * (0.5 + 0.5 * w) + 0.5);
        let r = 6.5 + fract(hb * 3.1) * 3.0;
        let c0 = vec2<f32>(cx + 1.0 + top_off + sway, gc + th + r * 0.5);
        let pp = vec2<f32>(gx + 0.5, y + 0.5);
        let d0 = (pp - c0) * vec2<f32>(1.0, 1.15);
        let d1 = pp - (c0 + vec2<f32>(-r * 0.75, -r * 0.35));
        let d2 = pp - (c0 + vec2<f32>(r * 0.75, -r * 0.3));
        let e = max(max(r - length(d0), r * 0.62 - length(d1)), r * 0.62 - length(d2));
        if (e > 0.0) {
            if (e < 1.3 && hash21(cell_key(gx, y, floor(t * 5.0 + hb * 3.0))) > 0.65) {
                continue;
            }
            var c = vec3<f32>(0.18, 0.47, 0.15);
            let ld = dot(normalize(d0 + vec2<f32>(1e-3)), vec2<f32>(sun_side * 0.8, 0.6));
            if (ld > 0.45 && e < 3.0) {
                c = vec3<f32>(0.55, 0.68, 0.22);
            } else if (ld < -0.35) {
                c = vec3<f32>(0.1, 0.3, 0.12);
            }
            if (hash21(floor(vec2<f32>(gx - sway, y) * 0.5)) > 0.78) {
                c *= 0.75;
            }
            return vec4<f32>(c, 1.0);
        }
    }
    return vec4<f32>(0.0);
}

fn cell_key(x: f32, y: f32, k: f32) -> vec2<f32> {
    return vec2<f32>(x + k * 17.0, y - k * 31.0);
}

fn pixel(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let cell = floor(vec2<f32>(uv.x * p.aspect, uv.y) * PX_ROWS);
    let q = (cell + 0.5) / PX_ROWS;
    let scroll = p.scroll * 8.0;

    // Following the cover: turn the sunset from orange to the game's hue (by how colourful it is).
    let game = max(p.color_b.rgb, vec3<f32>(0.0));
    let orange_h = atan2(1.7320508 * (0.55 - 0.25), 2.0 * 1.0 - 0.55 - 0.25);
    let game_h = atan2(1.7320508 * (game.g - game.b), 2.0 * game.r - game.g - game.b);
    let gm = max(max(game.r, game.g), max(game.b, 1e-4));
    let gsat = (gm - min(min(game.r, game.g), game.b)) / gm;
    let turn = (game_h - orange_h) * clamp(p.pad1, 0.0, 1.0) * smoothstep(0.08, 0.3, gsat);

    let zenith = px_tint(vec3<f32>(0.13, 0.1, 0.32), turn);
    let high = px_tint(vec3<f32>(0.42, 0.18, 0.45), turn);
    let low = px_tint(vec3<f32>(0.95, 0.42, 0.32), turn);
    let glow = px_tint(vec3<f32>(1.0, 0.72, 0.35), turn);
    let rim = px_tint(vec3<f32>(1.0, 0.62, 0.3), turn);

    // Sky: flat bands, checker-dithered where they meet.
    let horizon = 0.34;
    let hy = clamp((q.y - horizon) / (1.0 - horizon), 0.0, 1.0);
    let bf = hy * 10.0;
    var band = floor(bf);
    if (fract(bf) < 0.18 && fract((cell.x + cell.y) * 0.5) < 0.25) {
        band -= 1.0;
    }
    let k = clamp(band / 9.0, 0.0, 1.0);
    var col = mix(high, zenith, (k - 0.45) / 0.55);
    if (k < 0.12) {
        col = mix(glow, low, k / 0.12);
    } else if (k < 0.45) {
        col = mix(low, high, (k - 0.12) / 0.33);
    }

    // A few stars coming out high up.
    let s = hash21(cell);
    col = mix(col, vec3<f32>(1.0, 0.95, 0.85), step(0.994, s) * smoothstep(0.75, 0.95, q.y) * step(0.3, fract(t * 0.6 + s * 9.0)));

    // The low sun, with rings of glow round it.
    let sun = vec2<f32>(p.aspect * 0.64, horizon + 0.07 + 0.01 * sin(t * 0.05));
    let ds = length(cell + 0.5 - sun * PX_ROWS);
    if (ds < 15.0) {
        col = select(px_tint(vec3<f32>(1.0, 0.85, 0.5), turn * 0.6), vec3<f32>(1.0, 0.97, 0.8), ds < 11.0);
    } else {
        let ring = floor(ds / 6.0);
        col = mix(col, glow, clamp(0.5 - ring * 0.08, 0.0, 0.5));
    }

    // Clouds: thin high streaks, big puffs lit gold underneath (the sun is low) and darker on
    // top, and small quick ones low down.
    let sun_dir = normalize(sun * PX_ROWS - (cell + 0.5));
    let streak_off = t * 0.8 + scroll * 0.15;
    if (q.y > 0.62 && px_cloud(cell, streak_off, t, vec2<f32>(1.0, 14.0), 3.0) > 0.66) {
        col = mix(col, mix(high, rim, 0.5), 0.75);
    }
    let puff_off = t * 2.4 + scroll * 0.3;
    if (q.y > 0.45 && px_cloud(cell, puff_off, t, vec2<f32>(2.2, 4.0), 0.0) > 0.6) {
        let lit = px_cloud(cell + floor(sun_dir * 2.5 + 0.5), puff_off, t, vec2<f32>(2.2, 4.0), 0.0) <= 0.6;
        let top = px_cloud(cell + vec2<f32>(0.0, 2.0), puff_off, t, vec2<f32>(2.2, 4.0), 0.0) <= 0.6;
        var cc = mix(high, low, 0.45);
        if (lit) {
            cc = rim;
        } else if (top) {
            cc = mix(high, zenith, 0.4);
        }
        col = cc;
    }
    let low_off = t * 4.4 + scroll * 0.4;
    if (q.y > 0.36 && q.y < 0.55 && px_cloud(cell, low_off, t, vec2<f32>(3.0, 7.0), 7.0) > 0.66) {
        col = mix(low, rim, 0.4);
    }

    // Birds: dark wings flapping across the sunset.
    for (var b = 0; b < 5; b++) {
        let fb = f32(b);
        let hk = hash21(vec2<f32>(fb, 3.0));
        let bx = fract(t * (0.015 + 0.012 * hk) + hk) * (p.aspect + 0.4) - 0.2;
        let by = 0.58 + 0.3 * fract(hk * 5.3) + 0.02 * sin(t * 0.8 + fb);
        let rel = cell - floor(vec2<f32>(bx, by) * PX_ROWS);
        let ax = abs(rel.x);
        let up = fract(t * 3.0 + hk) < 0.5;
        if (ax <= 2.0 && select(rel.y == -floor(ax / 2.0), rel.y == ax, up)) {
            col = vec3<f32>(0.12, 0.06, 0.12);
        }
    }

    // Silhouettes, far to near, hazier towards the sun.
    let haze = exp(-length(q - sun) * 2.5);
    let mx = cell.x + floor(t * 0.3 + scroll * 0.1);
    let mh = px_ground(mx, 88.0, 60.0, 50.0, 1.0);
    if (cell.y < mh) {
        col = mix(mix(vec3<f32>(0.32, 0.18, 0.36), low, 0.35), glow, haze * 0.35);
        if (cell.y >= mh - 1.0) {
            col = mix(col, rim, 0.5);
        }
    }
    let hx = cell.x + floor(t * 0.8 + scroll * 0.25);
    let hh = px_ground(hx, 66.0, 30.0, 34.0, 6.0);
    if (cell.y < hh) {
        col = mix(mix(vec3<f32>(0.2, 0.1, 0.25), high, 0.2), glow, haze * 0.2);
        if (cell.y >= hh - 1.0) {
            col = mix(col, rim, 0.45);
        }
    }
    let ff = px_far_forest(cell, t * 1.8 + scroll * 0.5, t);
    if (ff > 0.0) {
        col = mix(vec3<f32>(0.11, 0.07, 0.14), glow, haze * 0.12);
        if (ff > 1.5) {
            col = mix(col, rim, 0.35);
        }
    }

    // The ground layer: trees, then the ground, then grass, all in world columns.
    let light = mix(vec3<f32>(1.0), low, 0.3) * 0.9;
    let gx = cell.x + floor(t * 4.8 + scroll * 2.0);
    let y = cell.y;
    let gh = px_ground(gx, 30.0, 10.0, 26.0, 4.0);
    let sun_side = select(-1.0, 1.0, q.x < sun.x);
    let tree = px_tree(gx, y, t, sun_side);
    if (tree.w > 0.0) {
        col = tree.xyz * light;
    }

    // Bushes: leafy mounds on the ground.
    for (var j = -1; j <= 1; j++) {
        let bb = floor(gx / 13.0) + f32(j);
        let hb = hash21(vec2<f32>(bb, 8.0));
        if (hb > 0.45) {
            let bx = bb * 13.0 + 3.0 + floor(fract(hb * 5.7) * 7.0);
            let bg = px_ground(bx, 30.0, 10.0, 26.0, 4.0);
            let br = 3.0 + fract(hb * 9.1) * 2.5;
            let sw = floor(px_wind(bx, t) * 0.7 + 0.5);
            let d = vec2<f32>(gx + 0.5 - bx - sw * step(bg + 2.0, y), y + 0.5 - bg) * vec2<f32>(0.8, 1.3);
            if (y >= bg && length(d) < br) {
                var c = select(vec3<f32>(0.14, 0.38, 0.12), vec3<f32>(0.42, 0.6, 0.18), d.y > br * 0.5 && d.x * sun_side > -0.5);
                if (hash21(vec2<f32>(gx, y) + bb) > 0.93) {
                    c = vec3<f32>(0.85, 0.25, 0.35);
                }
                col = c * light;
            }
        }
    }

    if (y < gh) {
        // Grass on top (hanging down unevenly), tiled dirt, stone deeper down, the odd ore.
        let depth = gh - y;
        let tile = floor(vec2<f32>(gx, y) / 3.0);
        let n = hash21(tile);
        let speck = hash21(vec2<f32>(gx, y) * 1.3);
        var c: vec3<f32>;
        let hang = 1.0 + floor(hash21(vec2<f32>(gx, 5.0)) * 3.0);
        if (depth <= 1.0) {
            c = vec3<f32>(0.36, 0.72, 0.22);
        } else if (depth <= hang) {
            c = vec3<f32>(0.2, 0.52, 0.16);
        } else if (depth < 12.0 + 7.0 * vnoise(vec2<f32>(gx / 9.0, 9.0))) {
            c = vec3<f32>(0.55, 0.36, 0.22) * (0.88 + 0.22 * n);
            if (speck > 0.9) {
                c *= 0.78;
            } else if (speck < 0.04) {
                c = vec3<f32>(0.5, 0.48, 0.45);
            }
        } else {
            c = vec3<f32>(0.44, 0.44, 0.47) * (0.85 + 0.25 * n);
            if (n > 0.95) {
                c = vec3<f32>(0.85, 0.5, 0.25);
            } else if (n < 0.03) {
                c = vec3<f32>(0.75, 0.72, 0.68);
            } else if (speck > 0.92) {
                c *= 0.75;
            }
        }
        // Tile seams, faintly.
        if ((fract(gx / 3.0) < 0.3 || fract(y / 3.0) < 0.3) && depth > hang && n > 0.5) {
            c *= 0.9;
        }
        col = c * light * mix(1.0, 0.4, smoothstep(3.0, 30.0, depth));
    } else {
        // Grass blades and flowers, bending further the higher up and the stronger the wind.
        for (var kk = 0; kk < 4; kk++) {
            let src = gx - f32(kk);
            let sg = px_ground(src, 30.0, 10.0, 26.0, 4.0);
            let dy = y - sg + 1.0;
            let clump = 0.3 + smoothstep(0.3, 0.7, vnoise(vec2<f32>(src / 7.0, 12.0)));
            let hs = hash21(vec2<f32>(src, 7.0));
            let flower = hash21(vec2<f32>(src, 9.0)) > 0.93;
            let bh = floor(hs * 4.5 * clump) + select(0.0, 1.0, flower);
            let shift = floor(px_wind(src, t) * dy * dy / 9.0 + 0.5);
            if (dy >= 1.0 && dy <= bh && f32(kk) == shift) {
                var c = mix(vec3<f32>(0.2, 0.5, 0.15), vec3<f32>(0.45, 0.75, 0.25), dy / max(bh, 1.0));
                if (flower && dy == bh) {
                    let fc = fract(hs * 13.0);
                    c = select(select(vec3<f32>(0.95, 0.85, 0.3), vec3<f32>(0.6, 0.4, 0.9), fc > 0.66), vec3<f32>(0.95, 0.3, 0.35), fc < 0.33);
                }
                col = c * light;
                break;
            }
        }
        // Mushrooms here and there.
        for (var m = -1; m <= 1; m++) {
            let src = gx + f32(m);
            if (hash21(vec2<f32>(src, 13.0)) < 0.015) {
                let sg = px_ground(src, 30.0, 10.0, 26.0, 4.0);
                if (y == sg && m == 0) {
                    col = vec3<f32>(0.9, 0.85, 0.75) * light;
                } else if (y == sg + 1.0) {
                    col = select(vec3<f32>(0.85, 0.2, 0.15), vec3<f32>(0.95, 0.9, 0.85), m == 0 && fract(src * 0.37) > 0.5) * light;
                }
            }
        }
    }

    // Leaves blowing across in the wind, tumbling as they go.
    for (var l = 0; l < 36; l++) {
        let fl = f32(l);
        let hk = hash21(vec2<f32>(fl, 21.0));
        let prog = fract(t * (0.025 + 0.03 * fract(hk * 3.3)) + hk);
        let lx = prog * (p.aspect + 0.4) - 0.2;
        let start = 0.3 + 0.5 * fract(hk * 5.1);
        let ly = start - 0.35 * prog * fract(hk * 7.7 + 0.4) + 0.025 * sin(t * 2.5 + fl * 1.7);
        let rel = cell - floor(vec2<f32>(lx, ly) * PX_ROWS);
        let ph = fract(t * 2.0 + hk * 4.0);
        let hit = select(rel.x == 0.0 && (rel.y == 0.0 || rel.y == 1.0), rel.y == 0.0 && (rel.x == 0.0 || rel.x == 1.0), ph < 0.5);
        if (hit) {
            let lc = fract(hk * 17.0);
            col = select(select(vec3<f32>(0.95, 0.6, 0.2), vec3<f32>(0.85, 0.75, 0.25), lc > 0.7), vec3<f32>(0.35, 0.65, 0.2), lc < 0.45) * light;
        }
    }

    // Wind: white streaks blowing across that curl into a loop now and then, trailing off.
    for (var w = 0; w < 6; w++) {
        let fw = f32(w);
        let hw = hash21(vec2<f32>(fw, 31.0));
        let y0 = 0.25 + 0.55 * fract(hw * 6.1);
        if (abs(q.y - y0) > 0.09) {
            continue;
        }
        for (var i = 0; i < 26; i++) {
            let ti = t - f32(i) * 0.025;
            var pos = vec2<f32>(fract(ti * 0.07 + hw) * (p.aspect + 0.6) - 0.3, y0 + 0.015 * sin(ti * 1.7 + fw * 2.0));
            let lp = fract(ti * 0.22 + fract(hw * 3.9));
            if (lp > 0.3 && lp < 0.5) {
                let ang = (lp - 0.3) / 0.2 * 6.2832;
                pos += 0.045 * vec2<f32>(sin(ang), 1.0 - cos(ang));
            }
            if (all(cell == floor(pos * PX_ROWS))) {
                col = mix(col, vec3<f32>(1.0, 0.98, 0.92), 0.75 * (1.0 - f32(i) / 26.0));
                break;
            }
        }
    }

    // Fireflies over the grass, drifting and pulsing.
    for (var f = 0; f < 12; f++) {
        let ffk = f32(f);
        let hk = hash21(vec2<f32>(ffk, 11.0));
        let fx = fract(hk * 3.7 + t * 0.006) * p.aspect + 0.04 * sin(t * 0.6 + ffk * 2.0);
        let fy = 0.2 + 0.18 * fract(hk * 7.1) + 0.03 * sin(t * 0.9 + ffk);
        let rel = abs(cell - floor(vec2<f32>(fx, fy) * PX_ROWS));
        let pulse = smoothstep(0.2, 1.0, sin(t * 2.0 + ffk * 4.0));
        if (rel.x + rel.y < 0.5) {
            col = mix(col, vec3<f32>(1.0, 1.0, 0.6), pulse);
        } else if (rel.x + rel.y < 1.5) {
            col = mix(col, vec3<f32>(0.9, 0.9, 0.4), pulse * 0.35);
        }
    }
    return srgb_lin(clamp(col, vec3<f32>(0.0), vec3<f32>(1.0)));
}

// Pixel art cave: the same chunky grid as `pixel`, underground. A dark back wall with glowing
// crystal veins, far rocks with stalactites over a still pool fed by a waterfall, then the near
// cave: rock with ore, stalactites and stalagmites, crystal clusters glowing (in the game's hue
// when the colours follow the cover) and flickering torches, lighting the rock in bands. Water
// drips from the stalactites, bats flit across, spores drift up and embers rise. Everything
// scrolls at its own speed (and further as you browse). Colours here are sRGB, converted at the end.

// Edges of the cave (base, amplitude, scale, seed for `px_ground`).
const CV_NEAR_FLOOR = vec4<f32>(24.0, 10.0, 30.0, 51.0);
const CV_NEAR_CEIL = vec4<f32>(16.0, 12.0, 28.0, 53.0);
const CV_FAR_FLOOR = vec4<f32>(34.0, 22.0, 45.0, 43.0);
const CV_FAR_CEIL = vec4<f32>(34.0, 18.0, 40.0, 41.0);
// The pool's surface (pixel rows).
const CV_WATER: f32 = 40.0;

// A floor's height (dir 1: rows below it are rock) or a ceiling's lowest row (dir -1: rows from it up are rock).
fn cv_edge(wx: f32, e: vec4<f32>, dir: f32) -> f32 {
    let h = px_ground(wx, e.x, e.y, e.z, e.w);
    return select(PX_ROWS - h, h, dir > 0.0);
}

// Stalactite / stalagmite of bucket `b` along an edge: (centre column, edge row, length); length 0: none.
fn cv_spike(b: f32, e: vec4<f32>, dir: f32, spacing: f32, len: f32) -> vec3<f32> {
    let hb = hash21(vec2<f32>(b, e.w + 40.0));
    if (hb < 0.3) {
        return vec3<f32>(0.0);
    }
    let cx = b * spacing + 1.0 + floor(fract(hb * 7.3) * (spacing - 2.0));
    let l = floor(len * (0.35 + 0.65 * fract(hb * 5.1)));
    return vec3<f32>(cx, cv_edge(cx, e, dir), l);
}

// The spikes along an edge at (wx, y): x = 1 inside, y = the side of the centre (-1, 0, 1), z = 0 at the base to 1 at the tip.
fn cv_spikes(wx: f32, y: f32, e: vec4<f32>, dir: f32, spacing: f32, len: f32) -> vec3<f32> {
    for (var j = -1; j <= 1; j++) {
        let s = cv_spike(floor(wx / spacing) + f32(j), e, dir, spacing, len);
        if (s.z <= 0.0) {
            continue;
        }
        let d = select(y - s.y, s.y - 1.0 - y, dir < 0.0);
        if (d < -2.0 || d >= s.z) {
            continue;
        }
        let hw = floor((1.2 + s.z * 0.12) * (1.0 - max(d, 0.0) / s.z) + 0.5);
        let dx = wx - s.x;
        if (abs(dx) <= hw) {
            return vec3<f32>(1.0, sign(dx), max(d, 0.0) / s.z);
        }
    }
    return vec3<f32>(0.0);
}

// Torch of bucket `b` on the near floor: (column, floor row, 1 if there is one, its hash).
fn cv_torch(b: f32) -> vec4<f32> {
    let hb = hash21(vec2<f32>(b, 61.0));
    let tx = b * 70.0 + 12.0 + floor(fract(hb * 7.3) * 46.0);
    return vec4<f32>(tx, cv_edge(tx, CV_NEAR_FLOOR, 1.0), select(0.0, 1.0, hb > 0.2), hb);
}

// Crystal cluster of bucket `b`, on the floor or the ceiling: (column, edge row, dir, hash; 0 if none).
fn cv_cluster(b: f32) -> vec4<f32> {
    let hb = hash21(vec2<f32>(b, 71.0));
    let cx = b * 41.0 + 6.0 + floor(fract(hb * 5.3) * 29.0);
    let up = fract(hb * 9.7) > 0.35;
    let ey = select(cv_edge(cx, CV_NEAR_CEIL, -1.0), cv_edge(cx, CV_NEAR_FLOOR, 1.0), up);
    return vec4<f32>(cx, ey, select(-1.0, 1.0, up), select(0.0, hb, hb > 0.3));
}

// Pixel-art light: in a few flat bands, not a smooth falloff.
fn cv_band(v: f32) -> f32 {
    return floor(clamp(v, 0.0, 1.2) * 4.0 + 0.5) / 4.0;
}

fn cave(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let cell = floor(vec2<f32>(uv.x * p.aspect, uv.y) * PX_ROWS);
    let q = (cell + 0.5) / PX_ROWS;
    let scroll = p.scroll * 8.0;
    let y = cell.y;

    // Following the cover: turn the crystals from cyan to the game's hue (by how colourful it is).
    let game = max(p.color_b.rgb, vec3<f32>(0.0));
    let cyan_h = atan2(1.7320508 * (0.85 - 1.0), 2.0 * 0.35 - 0.85 - 1.0);
    let game_h = atan2(1.7320508 * (game.g - game.b), 2.0 * game.r - game.g - game.b);
    let gm = max(max(game.r, game.g), max(game.b, 1e-4));
    let gsat = (gm - min(min(game.r, game.g), game.b)) / gm;
    let turn = (game_h - cyan_h) * clamp(p.pad1, 0.0, 1.0) * smoothstep(0.08, 0.3, gsat);
    let gem = px_tint(vec3<f32>(0.35, 0.85, 1.0), turn);
    let gem_hi = px_tint(vec3<f32>(0.8, 1.0, 1.0), turn);
    let gem_dk = px_tint(vec3<f32>(0.1, 0.3, 0.55), turn);
    let fire = vec3<f32>(1.0, 0.6, 0.25);

    // The back wall: dark stone in flat shades, cracked, with tiny crystals twinkling in it.
    let bx = cell.x + floor(t * 0.3 + scroll * 0.1);
    let wn = floor(fbm(vec2<f32>(bx / 40.0, y / 30.0)) * 6.0) / 6.0;
    var col = mix(vec3<f32>(0.03, 0.025, 0.06), vec3<f32>(0.1, 0.08, 0.15), wn);
    if (abs(vnoise(vec2<f32>(bx / 14.0, y / 10.0)) - 0.5) < 0.025) {
        col *= 0.55;
    }
    let tw = hash21(vec2<f32>(bx, y) + 0.37);
    if (tw > 0.996) {
        col = mix(col, gem_hi, 0.35 + 0.45 * smoothstep(0.3, 1.0, sin(t * 2.0 + tw * 900.0)));
    }
    // A soft glow deep in the cave, round the middle.
    col += gem_dk * 0.18 * floor(exp(-pow((q.y - 0.5) * 3.0, 2.0)) * 4.0) / 4.0;

    // Far rocks: a ceiling with stalactites and a floor with a pool between.
    let fx = cell.x + floor(t * 0.9 + scroll * 0.3);
    let far = mix(vec3<f32>(0.07, 0.06, 0.12), gem_dk, 0.22);
    let ff = cv_edge(fx, CV_FAR_FLOOR, 1.0);
    let fc = cv_edge(fx, CV_FAR_CEIL, -1.0);
    let fsf = cv_spikes(fx, y, CV_FAR_FLOOR, 1.0, 11.0, 14.0);
    let fsc = cv_spikes(fx, y, CV_FAR_CEIL, -1.0, 9.0, 24.0);
    if (y < ff || y >= fc) {
        col = far;
        if (y == ff - 1.0 || y == fc) {
            col = mix(far, gem, 0.22);
        }
    } else if (fsf.x > 0.0 || fsc.x > 0.0) {
        let side = select(fsc.y, fsf.y, fsf.x > 0.0);
        col = far * select(1.0, 0.75, side > 0.0);
    }
    // The pool, with ripples glinting on it.
    if (y < CV_WATER && y >= ff) {
        let dir = select(-1.0, 1.0, fract(y * 0.5) < 0.5);
        col = mix(gem_dk * 0.35, vec3<f32>(0.02, 0.03, 0.08), clamp((CV_WATER - y) / 10.0, 0.0, 0.7));
        if (vnoise(vec2<f32>(fx / 6.0 + t * 0.4 * dir, y)) > 0.74) {
            col = mix(col, gem, 0.45);
        }
        if (y == CV_WATER - 1.0 && hash21(vec2<f32>(fx, floor(t * 3.0))) > 0.25) {
            col = mix(col, gem_hi, 0.4);
        }
    }
    // A waterfall from a crack in the far ceiling into the pool, foaming where it lands.
    let m = fx - floor(fx / 240.0) * 240.0;
    if (m >= 100.0 && m < 106.0 && y >= CV_WATER - 1.0 && y < fc) {
        let s = fract((y + t * 30.0) / 6.0 + hash21(vec2<f32>(m, 4.0)) * 0.7);
        var w = mix(gem_dk * 0.8 + 0.08, gem_hi * 0.85, step(0.55, s));
        if (m == 100.0 || m == 105.0) {
            w *= 0.7;
        }
        col = w;
    } else if (m >= 96.0 && m < 110.0 && y < CV_WATER - 2.0 && y >= ff) {
        col = mix(col, gem, 0.35 * step(0.5, hash21(vec2<f32>(m, y + floor(t * 6.0)))));
    }
    if (m >= 97.0 && m < 109.0 && y >= CV_WATER - 1.0 && y < CV_WATER + 2.0 && y < fc) {
        if (hash21(vec2<f32>(m * 3.0 + y, floor(t * 8.0))) > 0.45) {
            col = mix(col, vec3<f32>(0.9, 0.97, 1.0), 0.8);
        }
    }

    // Rock pillars between, where stalactites met stalagmites: dark, wider at the ends, rimmed
    // with the crystals' light on one side.
    let mx = cell.x + floor(t * 1.8 + scroll * 0.7);
    for (var j = -1; j <= 1; j++) {
        let b = floor(mx / 110.0) + f32(j);
        let hb = hash21(vec2<f32>(b, 87.0));
        if (hb < 0.35) {
            continue;
        }
        let cx = b * 110.0 + 20.0 + floor(fract(hb * 6.1) * 70.0);
        let end = pow(abs(q.y - 0.5) * 2.0, 3.0);
        let hw = floor(4.0 + fract(hb * 3.3) * 5.0 + 14.0 * end + vnoise(vec2<f32>(y / 5.0, b)) * 3.0);
        let dx = mx - cx;
        if (abs(dx) <= hw) {
            var c = mix(vec3<f32>(0.11, 0.1, 0.17), gem_dk, 0.2);
            if (dx == -hw) {
                c = mix(c, gem, 0.3);
            } else if (dx > hw - 2.0) {
                c *= 0.7;
            } else if (hash21(floor(vec2<f32>(mx, y) / 3.0) + b) > 0.85) {
                c *= 0.85;
            }
            col = c;
        }
    }

    // The near cave, lit by torches and crystals.
    let gx = cell.x + floor(t * 3.0 + scroll * 1.5);
    let ef = cv_edge(gx, CV_NEAR_FLOOR, 1.0);
    let ec = cv_edge(gx, CV_NEAR_CEIL, -1.0);
    var warm = 0.0;
    var cool = 0.0;
    for (var j = -1; j <= 1; j++) {
        let tt = cv_torch(floor(gx / 70.0) + f32(j));
        if (tt.z > 0.0) {
            let fl = 0.9 + 0.07 * sin(t * 13.0 + tt.w * 20.0) + 0.05 * sin(t * 29.0 + tt.w * 7.0);
            let d = length(vec2<f32>(gx, y) - vec2<f32>(tt.x, tt.y + 7.0));
            warm += pow(max(0.0, 1.0 - d / (62.0 * fl)), 1.5) * fl;
        }
        let cc = cv_cluster(floor(gx / 41.0) + f32(j));
        if (cc.w > 0.0) {
            let d = length(vec2<f32>(gx, y) - vec2<f32>(cc.x, cc.y + cc.z * 4.0));
            cool += pow(max(0.0, 1.0 - d / 34.0), 2.0) * (0.65 + 0.35 * sin(t * 1.3 + cc.w * 10.0));
        }
    }
    let light = vec3<f32>(0.2, 0.19, 0.27) + fire * cv_band(warm) + gem * cv_band(cool) * 0.8;

    let rock = y < ef || y >= ec;
    let sf = cv_spikes(gx, y, CV_NEAR_FLOOR, 1.0, 15.0, 18.0);
    let sc = cv_spikes(gx, y, CV_NEAR_CEIL, -1.0, 12.0, 34.0);
    if (rock || sf.x > 0.0 || sc.x > 0.0) {
        let tile = floor(vec2<f32>(gx, y) / 4.0);
        let n = hash21(tile);
        let speck = hash21(vec2<f32>(gx, y) * 1.3);
        var c = vec3<f32>(0.32, 0.29, 0.36) * (0.85 + 0.25 * n);
        if (speck > 0.92) {
            c *= 0.78;
        }
        if ((fract(gx / 4.0) < 0.25 || fract(y / 4.0) < 0.25) && n > 0.5) {
            c *= 0.88;
        }
        var glow = vec3<f32>(0.0);
        if (rock) {
            let depth = select(y - ec + 1.0, ef - y, y < ef);
            if (depth <= 1.0) {
                c = select(vec3<f32>(0.26, 0.24, 0.3), vec3<f32>(0.48, 0.45, 0.52), y < ef);
                // Moss on the floor here and there.
                if (y < ef && vnoise(vec2<f32>(gx / 8.0, 17.0)) > 0.62) {
                    c = vec3<f32>(0.25, 0.48, 0.36);
                }
            } else if (depth > 3.0 && n > 0.965 && speck > 0.35) {
                c = select(vec3<f32>(0.95, 0.75, 0.25), vec3<f32>(0.75, 0.55, 0.2), speck > 0.7);
            } else if (depth > 3.0 && n < 0.03 && speck > 0.35) {
                glow = mix(gem_dk, gem_hi, step(0.75, speck)) * mix(1.0, 0.45, smoothstep(4.0, 24.0, depth))
                    * (0.7 + 0.3 * step(0.97, hash21(vec2<f32>(gx, y + floor(t * 4.0)))));
            }
            c *= mix(1.0, 0.35, smoothstep(2.0, 24.0, depth));
        } else {
            let sp = select(sc, sf, sf.x > 0.0);
            c *= select(1.0, 0.72, sp.y > 0.0) * (1.0 + 0.15 * sp.z);
        }
        col = select(c * light, glow, glow.x + glow.y + glow.z > 0.0);
    }

    // Glowing mushrooms on the floor: pale stems, caps in the crystals' colour.
    for (var k = -1; k <= 1; k++) {
        let src = gx + f32(k);
        if (hash21(vec2<f32>(src, 83.0)) < 0.03) {
            let sg = cv_edge(src, CV_NEAR_FLOOR, 1.0);
            let tall = 1.0 + floor(hash21(vec2<f32>(src, 84.0)) * 2.0);
            if (k == 0 && y >= sg && y < sg + tall) {
                col = vec3<f32>(0.85, 0.83, 0.78) * light;
            } else if (y == sg + tall) {
                col = mix(gem, gem_hi, select(0.0, 0.6, k == 0)) * (0.85 + 0.15 * sin(t * 2.0 + src));
            }
        }
    }

    // Crystal clusters: three shards leaning out from the rock, glinting now and then.
    for (var j = -1; j <= 1; j++) {
        let cc = cv_cluster(floor(gx / 41.0) + f32(j));
        if (cc.w <= 0.0) {
            continue;
        }
        let d = select(cc.y - 1.0 - y, y - cc.y, cc.z > 0.0);
        if (d < -1.0 || d > 18.0) {
            continue;
        }
        for (var s = -1; s <= 1; s++) {
            let fs = f32(s);
            let len = 5.0 + floor(fract(cc.w * (3.0 + fs * 1.7)) * 6.0) + select(0.0, 6.0, s == 0);
            let bxs = cc.x + fs * 3.0;
            let dx = gx - bxs - floor(fs * 0.4 * max(d, 0.0) + 0.5);
            // Two columns wide (three for the middle one), coming to a point.
            let hw = select(1.0, 1.5, s == 0) * select(1.0, 0.5, d >= len - 2.0);
            if (d >= -1.0 && d < len && abs(dx) <= hw && (hw >= 1.0 || dx <= 0.0)) {
                var c = gem;
                if (d >= len - 2.0 || dx < 0.0) {
                    c = gem_hi;
                } else if (dx > 0.0) {
                    c = gem_dk * 1.3;
                }
                if (hash21(vec2<f32>(gx * 7.0 + y, floor(t * 3.0 + cc.w * 5.0))) > 0.96) {
                    c = vec3<f32>(1.0);
                }
                col = c;
            }
        }
    }

    // Torches: a post with a flickering flame, embers rising off it.
    for (var j = -1; j <= 1; j++) {
        let tt = cv_torch(floor(gx / 70.0) + f32(j));
        if (tt.z <= 0.0) {
            continue;
        }
        if (gx == tt.x && y >= tt.y && y < tt.y + 5.0) {
            col = select(vec3<f32>(0.45, 0.3, 0.16), vec3<f32>(0.3, 0.3, 0.33), y == tt.y + 4.0) * light;
        }
        let r = y - tt.y - 5.0;
        let fr = floor(t * 10.0 + tt.w * 7.0);
        let wob = floor(hash21(vec2<f32>(fr, tt.w * 13.0)) * 3.0) - 1.0;
        let tall = 3.0 + step(0.5, hash21(vec2<f32>(fr, tt.w * 29.0)));
        let dx = gx - tt.x - select(0.0, wob, r >= 2.0);
        if (r >= 0.0 && r < tall && abs(dx) <= select(0.0, 1.0, r < 2.0)) {
            var c = vec3<f32>(1.0, 0.55, 0.15);
            if (r == 0.0 && dx == 0.0) {
                c = vec3<f32>(1.0, 0.97, 0.75);
            } else if (dx == 0.0 && r < 2.0) {
                c = vec3<f32>(1.0, 0.85, 0.35);
            } else if (r == tall - 1.0) {
                c = vec3<f32>(0.9, 0.3, 0.1);
            }
            col = c;
        }
        for (var e = 0; e < 4; e++) {
            let he = hash21(vec2<f32>(f32(e), tt.w * 31.0));
            let ph = fract(t * (0.3 + 0.2 * he) + he);
            let ex = tt.x + floor(sin(t * 2.0 + f32(e) * 2.0) * 3.0 * ph + 0.5);
            let ey = tt.y + 8.0 + floor(ph * 30.0);
            if (gx == ex && y == ey) {
                col = mix(col, vec3<f32>(1.0, 0.6, 0.2), 1.0 - ph);
            }
        }
    }

    // Water dripping off the stalactites, splashing on the floor.
    for (var j = -1; j <= 1; j++) {
        let b = floor(gx / 12.0) + f32(j);
        let st = cv_spike(b, CV_NEAR_CEIL, -1.0, 12.0, 34.0);
        let hd = hash21(vec2<f32>(b, 77.0));
        if (st.z <= 0.0 || hd < 0.45) {
            continue;
        }
        let tip = st.y - st.z;
        let fy = cv_edge(st.x, CV_NEAR_FLOOR, 1.0);
        let ph = fract(t * (0.25 + 0.15 * hd) + hd * 7.0);
        let drop = mix(gem_hi, vec3<f32>(1.0), 0.4);
        if (ph < 0.4) {
            if (ph > 0.2 && gx == st.x && y == tip - 1.0) {
                col = mix(col, drop, 0.8);
            }
        } else if (ph < 0.85) {
            let f = (ph - 0.4) / 0.45;
            if (gx == st.x && y == floor(tip - 1.0 - f * f * (tip - 1.0 - fy))) {
                col = drop;
            }
        } else {
            let a = abs(gx - st.x);
            let up = select(0.0, 1.0, ph < 0.93);
            if ((a == 1.0 && y == fy + up) || (a == 2.0 && y == fy + 1.0 - up)) {
                col = mix(col, drop, 0.8);
            }
        }
    }

    // Bats flitting across the cave, both ways.
    for (var b = 0; b < 5; b++) {
        let fb = f32(b);
        let hk = hash21(vec2<f32>(fb, 91.0));
        let prog = fract(t * (0.02 + 0.02 * fract(hk * 3.1)) + hk);
        let bxp = select(1.0 - prog, prog, hk > 0.5) * (p.aspect + 0.3) - 0.15;
        let byp = 0.52 + 0.3 * fract(hk * 5.7) + 0.04 * sin(t * 1.7 + fb * 2.0) + 0.015 * sin(t * 5.3 + fb);
        let rel = cell - floor(vec2<f32>(bxp, byp) * PX_ROWS);
        let ax = abs(rel.x);
        let up = fract(t * 6.0 + hk) < 0.5;
        let wing = select(-floor(ax / 2.0), floor((ax + 1.0) / 2.0), up);
        if ((ax == 0.0 && (rel.y == 0.0 || rel.y == -1.0)) || (ax >= 1.0 && ax <= 3.0 && rel.y == wing) || (ax == 1.0 && rel.y == 1.0 && !up)) {
            col = vec3<f32>(0.07, 0.05, 0.1);
        }
    }

    // Glowing spores drifting up and pulsing.
    for (var f = 0; f < 24; f++) {
        let fk = f32(f);
        let hk = hash21(vec2<f32>(fk, 97.0));
        let fx2 = fract(hk * 3.7 + t * 0.004) * p.aspect + 0.03 * sin(t * 0.7 + fk * 2.0);
        let fy2 = fract(t * (0.01 + 0.015 * fract(hk * 9.1)) + hk * 5.3) * 1.1 - 0.05;
        let rel = abs(cell - floor(vec2<f32>(fx2, fy2) * PX_ROWS));
        let pulse = 0.4 + 0.6 * smoothstep(-0.2, 1.0, sin(t * 1.8 + fk * 3.0));
        if (rel.x + rel.y < 0.5) {
            col = mix(col, gem_hi, pulse);
        } else if (rel.x + rel.y < 1.5 && hk > 0.6) {
            col = mix(col, gem, pulse * 0.3);
        }
    }
    return srgb_lin(clamp(col, vec3<f32>(0.0), vec3<f32>(1.0)));
}

@fragment
fn fragment(in: VertexOutput) -> @location(0) vec4<f32> {
    let uv = vec2<f32>(in.uv.x, 1.0 - in.uv.y);
    let t = p.time * p.speed * 0.25;
    var col: vec3<f32>;
    let style = i32(p.style + 0.5);
    if (style == 0) {
        col = aurora(uv, t);
    } else if (style == 1) {
        col = waves(uv, t);
    } else if (style == 2) {
        col = nebula(uv, t);
    } else if (style == 7) {
        // Driven by the clock (seconds of the day), like the real menu.
        col = ps2(uv, p.pad0);
    } else if (style == 9) {
        col = pixel(uv, p.time * p.speed * 0.75);
    } else if (style == 10) {
        col = cave(uv, p.time * p.speed * 0.75);
    } else if (style == 8) {
        col = xbox(uv, p.time * p.speed * 0.6);
    } else if (style == 6) {
        col = galactic(uv, p.time * p.speed * 0.25);
    } else if (style == 5) {
        col = synthwave(uv, p.time * p.speed);
    } else if (style == 3) {
        col = gradient(uv, t);
    } else {
        col = p.color_a.rgb;
    }
    col = col * p.intensity;
    // vignette
    let v = length((in.uv - vec2<f32>(0.5)) * vec2<f32>(1.0, 0.8));
    col *= 1.0 - smoothstep(0.35, 0.95, v) * 0.55;
    // dither to avoid banding in dark gradients (a fixed pattern: one that changes every frame
    // makes recordings of the screen shimmer and compress badly, and looks no different)
    col += (hash21(in.uv * 1000.0) - 0.5) / 255.0;
    return vec4<f32>(col, 1.0);
}
