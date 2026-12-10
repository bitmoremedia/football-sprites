#version 140

// Grass, mown: two tones of green in one of five patterns (turf.x), something for the eye
// to measure a moving ball against. mow.w is how wide a band of it is, in this world's
// metres. It has a GRAIN: fine fibres lying the way each band was mown, tufts among them,
// and soft lighter and darker patches a few metres across over everything (the lighter a
// little drier and yellower, the darker lusher). Like the paint's unevenness the
// grain is in the grass, not the screen, and is left out where it would be too fine on the
// screen to show (seen from far off the grass is two flat tones). The patterns and their
// look are the owner's five drawings of 10 Dec 2026, and the grain is football-game's
// (its match/view/grass.lua: fibres along the mowing, and a mottle), made here by the
// shader instead of from textures.
//
// It is GRASS, NOT A DRAWING OF IT (the owner, 10 Dec 2026: "the edges of the lines of the
// two grass tone patterns should not be so straight", and of a first go at that: "too wavey
// and predictable ... needs to look organic and slightly less uniform, the grass pattern
// is too intense and blurry too. needs to be subtle"). How far to take it is ON TRIAL
// (look_a and look_b, which LOOK under MENU sets): where one band meets the next the edge
// can stray, be ragged with the tufts along it and be soft, and the mowing can show more in
// some places than others. What it costs a phone is counted in lookups of noise for each
// bit of grass: 4 as it was, up to 8 with everything on, so the look that is chosen should
// then be made with as few as will do. Over it, the
// lines of football-game's pitch at this world's scale (main/main.script sets them from
// play/kick.lua's copy of that game's numbers): the middle of the pitch is at 0, 0 and
// it runs along y.
//
// The lines are PAINT ON GRASS: as wide as the match has them (pitch_a.z, which is the
// match's own line: a ball is out past its outer edge), their edges a little uneven and
// the grass showing through a little in places. The unevenness is in the grass, not the
// screen: it stays where it is as the camera moves, and it is left out where a line is too
// thin on the screen to show it (it would only flicker). The two penalty spots and the
// centre spot are the same paint. Nothing is drawn where a goal stands but its goal line.

in highp vec2 var_at;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 grass;   // the lighter tone
    mediump vec4 mow;     // the darker tone, and how wide a band is
    highp vec4 turf;      // the pattern (0 stripes along the pitch, 1 bands across it, 2 diamonds, 3 squares, 4 stripes
                          // corner to corner); how wide a fibre of the grain is and how long; how big a patch of the mottle
    highp vec4 pitch_a;   // half its length, half its width, half a line's width, 1 = draw the lines
    highp vec4 pitch_b;   // penalty area: depth, half width; goal area: depth, half width
    highp vec4 pitch_c;   // penalty spot from the goal line, penalty arc radius, centre circle radius, ovals' share along
    highp vec4 pitch_d;   // goal: half width, depth (neither is drawn); corner arc radius
    highp vec4 marker;    // a ring on the grass: its middle x, y, its inside and outside radius (0: none)
    // ON TRIAL (LOOK under MENU, main/main.script's LOOKS), until the owner has chosen one:
    highp vec4 look_a;    // a band's edge: how far it strays, how far the tufts along it push it, how soft it is; the grain's strength
    highp vec4 look_b;    // the tufts' share of the grain, how unevenly the mowing shows, how much the patches' colour differs, the patches' strength
};

const float EDGE = 0.24;                       // how far a line's edge wanders, of half its width
const vec3 PAINT = vec3(0.97, 0.98, 0.95);
const float COVER = 0.97;                      // how much of the grass the paint hides at its thickest

float hash(highp vec2 p)
{
    highp vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// 0 to 1, smooth over the grass: one bump about every 1 of p
float noise(highp vec2 p)
{
    highp vec2 i = floor(p);
    highp vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// two of them at once, for little more than one costs
vec2 hash2(highp vec2 p)
{
    highp vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

vec2 noise2(highp vec2 p)
{
    highp vec2 i = floor(p);
    highp vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

const float TUFT = 1.3;                        // how far across a tuft is, in fibre widths
const vec3 DRY = vec3(1.05, 1.0, 0.88);        // the lighter patches' colour, of the grass's
const vec3 LUSH = vec3(0.96, 1.0, 1.06);       // and the darker's

// how much wider than it should be the paint is here (set once for each bit of grass, in lines)
float wander;

// how much of a line's paint is here, d from its middle
float paint(float d)
{
    float w = max(fwidth(d), 1e-5);
    float hw = pitch_a.z + wander;
    return 1.0 - smoothstep(hw - w, hw + w, abs(d));
}

// how much of a spot's paint is here, q from its middle: as far across as two lines are wide
float spot(vec2 q)
{
    float d = length(q);
    float w = max(fwidth(d), 1e-5);
    float r = 2.0 * pitch_a.z + wander;
    return 1.0 - smoothstep(r - w, r + w, d);
}

// the sides of a box: half its width across, from y0 to y1 along
float box(vec2 p, float hw, float y0, float y1)
{
    float inx = step(abs(p.x), hw + pitch_a.z);
    float iny = step(y0 - pitch_a.z, p.y) * step(p.y, y1 + pitch_a.z);
    float sides = paint(abs(p.x) - hw) * iny;
    float ends = max(paint(p.y - y0), paint(p.y - y1)) * inx;
    return max(sides, ends);
}

// an oval line of radius r across (r times the ovals' share along), about c
float oval(vec2 p, vec2 c, float r)
{
    vec2 q = vec2(p.x - c.x, (p.y - c.y) / pitch_c.w);
    return paint(length(q) - r);
}

// (grain: 1 where a line is wide enough on the screen for its paint's unevenness to be seen)
float lines(vec2 at, float grain)
{
    float L = pitch_a.x, W = pitch_a.y;
    wander = (noise(at / (pitch_a.z * 0.6)) - 0.5) * pitch_a.z * EDGE * grain;
    // (both halves are the same: the far one is this one turned round)
    vec2 p = vec2(abs(at.x), -abs(at.y)); // the goal line at y = -L
    float k = box(at, W, -L, L);                                  // touchlines and goal lines
    k = max(k, paint(at.y) * step(abs(at.x), W));                 // halfway
    k = max(k, oval(at, vec2(0.0), pitch_c.z));                   // centre circle
    k = max(k, spot(at));                                         // centre spot
    k = max(k, box(p, pitch_b.y, -L, -L + pitch_b.x));            // penalty area
    k = max(k, box(p, pitch_b.w, -L, -L + pitch_b.z));            // goal area
    vec2 pen = vec2(0.0, -L + pitch_c.x);
    k = max(k, spot(p - pen));                                    // penalty spot
    k = max(k, oval(p, pen, pitch_c.y) * step(-L + pitch_b.x, p.y)); // the arc, outside the area
    float inside = step(p.x, W) * step(-L, p.y);
    k = max(k, oval(p, vec2(W, -L), pitch_d.z) * inside);          // corner arcs
    return k;
}

// 0 in one band and 1 in the next, along one direction, soft over SOFT or a pixel
// (a band's edges are at t = a whole number and a half)
float bands(float t)
{
    float f = abs(fract(t * 0.5) - 0.5) * 2.0;
    float w = max(fwidth(t), look_a.z / mow.w);
    return smoothstep(0.5 - w, 0.5 + w, f);
}

// 0 where the grass is the lighter tone and 1 where the darker, and the way it was mown there
float mown(vec2 at, out vec2 way)
{
    const float R = 0.70710678;
    float w = mow.w;
    way = vec2(0.0, 1.0);
    if (turf.x < 0.5) {            // stripes along the pitch, an edge through its middle
        return bands(at.x / w + 0.5);
    }
    if (turf.x < 1.5) {            // bands across it, an edge on the halfway line
        way = vec2(1.0, 0.0);
        return bands(at.y / w + 0.5);
    }
    if (turf.x < 3.5) {            // squares, and diamonds: squares stood on a corner
        vec2 q = turf.x < 2.5 ? vec2(at.x + at.y, at.y - at.x) / (2.0 * w) : at / w;
        float a = bands(q.x);
        float b = bands(q.y);
        float k = a + b - 2.0 * a * b;
        // (the lighter were mown one way and the darker across that)
        if (turf.x < 2.5) {
            way = k < 0.5 ? vec2(R, R) : vec2(-R, R);
        } else {
            way = k < 0.5 ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
        }
        return k;
    }
    way = vec2(R, R);              // stripes from corner to corner
    return bands((at.x - at.y) * R / w + 0.5);
}

void main()
{
    // (px: how much of the grass one pixel covers)
    float px = max(max(fwidth(var_at.x), fwidth(var_at.y)), 1e-6);
    float fine = clamp(turf.y / px - 0.5, 0.0, 1.0);
    float patch = noise(var_at / turf.w);
    // (where the mowing is, here: an edge strays slowly and far and, across that, quicker and
    // less, more in some places than in others, and neither the way the bands run)
    vec2 bend = vec2(0.0);
    if (look_a.x > 0.0) {
        vec2 slow = noise2(vec2(dot(var_at, vec2(0.8, 0.6)), dot(var_at, vec2(-0.6, 0.8))) / 4.3) - 0.5;
        vec2 quick = noise2(vec2(dot(var_at, vec2(0.6, -0.8)), dot(var_at, vec2(0.8, 0.6))) / 1.15 + 7.7) - 0.5;
        bend = (slow + quick * (0.15 + 0.7 * patch)) * look_a.x;
    }
    bool tufty = fine > 0.0 && (look_a.y > 0.0 || look_b.x > 0.0);
    vec2 tuft = tufty ? noise2(var_at / (turf.y * TUFT)) - 0.5 : vec2(0.0);
    vec2 way;
    float k = mown(var_at + bend + tuft * (look_a.y * fine), way);
    k *= 1.0 + (patch - 0.5) * look_b.y;
    vec3 green = mix(grass.rgb, mow.rgb, k);
    float patches = clamp(turf.w / px * 0.1, 0.0, 1.0);
    float shade = (patch - 0.5) * look_b.w * patches;
    if (fine > 0.0) {
        vec2 q = vec2(dot(var_at, vec2(way.y, -way.x)) / turf.y, dot(var_at, way) / turf.z);
        float second = look_b.x > 0.99 ? tuft.x : mix(noise(q * vec2(2.3, 1.7) + 31.7) - 0.5, tuft.x, look_b.x);
        shade += ((noise(q) - 0.5) * 0.6 + second * 0.4) * look_a.w * fine;
    }
    green *= (1.0 + shade) * mix(vec3(1.0), mix(LUSH, DRY, patch), patches * look_b.z);
    vec3 col = green;
    if (pitch_a.w > 0.5) {
        float hw = pitch_a.z;
        float grain = clamp(hw / (fwidth(var_at.x) * 1.5) - 0.5, 0.0, 1.0);
        float white = lines(var_at, grain);
        if (white > 0.0) {
            // thinner in patches a few lines' widths across, and speckled finer than a line
            float thin = mix(0.86, 1.0, noise(var_at / (hw * 4.0))) * mix(0.9, 1.0, noise(var_at / (hw * 0.45)));
            col = mix(green, PAINT, white * COVER * mix(1.0, thin, grain));
        }
    }
    if (marker.w > 0.0) {
        // (the man the pad drives, in the match: main/match_mode.lua)
        float d = length(var_at - marker.xy);
        float w = max(fwidth(d), 1e-5);
        float ring = smoothstep(marker.z - w, marker.z + w, d) * (1.0 - smoothstep(marker.w - w, marker.w + w, d));
        col = mix(col, vec3(1.0, 0.93, 0.35), ring * 0.9);
    }
    out_fragColor = vec4(col, 1.0);
}
