#version 140

// Grass, mown: two tones of green in one of eight patterns (turf.x; one of them, TARTAN, has
// a third tone darker again, and one, PLAIN, is all one tone between the two), something for the eye
// to measure a moving ball against. mow.w is how wide a band of it is, in this world's
// metres. It has a GRAIN: fine fibres lying the way each band was mown, and tufts among
// them. Like the paint's unevenness the
// grain is in the grass, not the screen, and is left out where it would be too fine on the
// screen to show (seen from far off the grass is two flat tones). The patterns and their
// look are the owner's five drawings of 10 Dec 2026, and the grain is football-game's
// (its match/view/grass.lua: fibres along the mowing), made here by the
// shader instead of from textures. It has NO PATCHES, lighter and darker or of another
// colour, a few metres across: they were tried, and from far off, where the grain is not
// seen, they were all there was to see and the ground looked lumpy (the owner had them
// taken out, 10 Dec 2026).
//
// It is GRASS, NOT A DRAWING OF IT (the owner, 10 Dec 2026: "the edges of the lines of the
// two grass tone patterns should not be so straight", and of a first go at that: "too wavey
// and predictable ... needs to look organic and slightly less uniform, the grass pattern
// is too intense and blurry too. needs to be subtle"). So (the owner chose this of four
// looks tried): where one band meets the next the edge strays, is ragged with the tufts
// along it and is a little soft.
// What it costs a phone is counted in lookups of noise for each bit of grass (each is one
// read of noise.png: see SMOOTH NOISE): 3 for the mowing's edges and the lines' wander, 2
// more where the grain shows and 2 more on a line, so anything added here should take the
// place of something.
//
// ITS TWO GREENS (grass and mow, in ground.material) are the owner's choice of five tried,
// which came from measuring the grass in 19 photographs of real, well kept pitches
// (10 Dec 2026): its hue there is 71 to 112 and most often about 84 (ours had been 110: a
// purer, bluer green than nearly all of them), it is about as strong a colour as ours
// (0.54 of the way from grey; ours 0.50), and where the mowing shows clearly the darker
// tone is 0.88 to 0.93 as bright as the lighter (ours had been 0.82) and the same hue. So:
// hue 90 and 91, as strong as before, and the darker 0.94 as bright as the lighter (the
// owner's choice of four tried, from 0.88 to 0.96: "i like 6%"). Over it, the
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

uniform lowp sampler2D noise_tex;

uniform fs_uniforms
{
    mediump vec4 grass;   // the lighter tone
    mediump vec4 mow;     // the darker tone, and how wide a band is
    highp vec4 turf;      // the pattern (0 stripes along the pitch, 1 bands across it, 2 diamonds, 3 squares, 4 stripes
                          // corner to corner, 5 rings about the centre spot, 6 tartan, 7 plain); how wide a fibre of the grain is and how long (w: not used)
    highp vec4 pitch_a;   // half its length, half its width, half a line's width, 1 = draw the lines
    highp vec4 pitch_b;   // penalty area: depth, half width; goal area: depth, half width
    highp vec4 pitch_c;   // penalty spot from the goal line, penalty arc radius, centre circle radius, ovals' share along
    highp vec4 pitch_d;   // goal: half width, depth (neither is drawn); corner arc radius
    highp vec4 marker;    // a ring on the grass: its middle x, y, its inside and outside radius (0: none)
    highp vec4 zones;     // (for testing) two thin rings: their middle x, y, the radius of each (0: none)
    highp vec4 stadium;   // (in a match: play/stadium.lua) how far out the boards are, to either side and to either end, and the stands' fronts (0: no stadium)
    highp vec4 funnel;    // (for testing) your man's passing funnel: its point x, y, how far it reaches (0: none), the cosine of its half angle
    highp vec4 funnel_to; // ... the way it points (x, y: a unit), and the middle x, y of the man a tap would go to (far away: nobody)
    highp vec4 funnel_thru; // ... and the middle x, y of the man THRU would go to (far away: nobody)
};

// round a stadium's pitch: the ground between the boards and the stands, and beyond the stands
const vec3 TRACK = vec3(0.33, 0.37, 0.31);
const vec3 OUTSIDE = vec3(0.24, 0.26, 0.25);

const float EDGE = 0.24;                       // how far a line's edge wanders, of half its width
const vec3 PAINT = vec3(0.97, 0.98, 0.95);
const float COVER = 0.97;                      // how much of the grass the paint hides at its thickest

// SMOOTH NOISE, 0 to 1 over the grass: one bump about every 1 of p. A number at every
// corner of a grid, and smoothly from one to the next between them. The corners' numbers are
// a picture's (noise.png, made by tools/grass_noise.py: three numbers at each corner, and it
// repeats every 256 squares), read once here with the graphics chip smoothing between the four
// corners, where they used to be worked out, four corners at a time, for every bit of grass
// in every frame: that was most of what the grass cost, and the grass was nearly half of
// what a frame of the match cost a phone.
const float CELLS = 256.0;

vec3 corners(highp vec2 p)
{
    highp vec2 i = floor(p);
    highp vec2 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return texture(noise_tex, (mod(i, CELLS) + f + 0.5) / CELLS).rgb;
}

float noise(highp vec2 p)
{
    return corners(p).b;
}

// two of them at once
vec2 noise2(highp vec2 p)
{
    return corners(p).rg;
}

const float GRAIN = 0.22;                      // how much lighter and darker the fibres and tufts make it (0: none)
const float TARTAN = 0.8;                      // tartan's step from one of its three tones to the next, of the step between the two
const float TUFT = 1.3;                        // how far across a tuft is, in fibre widths
const float STRAY = 0.16;                      // a band's edge strays: about this far in all, in this world's metres
const float RAG = 0.045;                       // and the tufts along it push it about this far in all
const float SOFT = 0.009;                      // and one band turns into the next over about twice this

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
    float w = max(fwidth(t), SOFT / mow.w);
    return smoothstep(0.5 - w, 0.5 + w, f);
}

// CIRCLES' rings: where at is among them (as a circle, where the pitch's circles are ovals)
// and how wide one is: 2/3 of the centre circle's radius, so that an edge is under its line
// (the middle is a disc a third of it across, then a ring out to the line, and so on out;
// where no pitch is drawn, as wide as a band)
vec2 ringed(vec2 at, out float w)
{
    w = pitch_c.z > 0.0 ? pitch_c.z / 1.5 : mow.w;
    return vec2(at.x, at.y / (pitch_c.w > 0.0 ? pitch_c.w : 1.0));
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
    if (turf.x < 4.5) {            // stripes from corner to corner
        way = vec2(R, R);
        return bands((at.x - at.y) * R / w + 0.5);
    }
    if (turf.x < 5.5) {            // rings about the centre spot, mown round and round (main lays the grain round them)
        float wide;
        return bands(length(ringed(at, wide)) / wide);
    }
    if (turf.x < 6.5) {            // tartan: mown in stripes along the pitch and then in bands across it, on the squares' lines.
        // Where neither darkened it, the lighter tone; where one did, TARTAN of the way to the
        // darker; where both did, that far again (past the darker tone: a third, darker still)
        float a = bands(at.x / w);
        float b = bands(at.y / w);
        way = a + b - 2.0 * a * b < 0.5 ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
        return (a + b) * TARTAN;
    }
    return 0.5;                    // plain: not mown in a pattern at all, and between the two tones
}

void main()
{
    if (stadium.x > 0.0 && (abs(var_at.x) > stadium.x || abs(var_at.y) > stadium.y)) {
        bool beyond = abs(var_at.x) > stadium.z || abs(var_at.y) > stadium.w;
        out_fragColor = vec4(beyond ? OUTSIDE : TRACK, 1.0);
        return;
    }
    // (px: how much of the grass one pixel covers)
    float px = max(max(fwidth(var_at.x), fwidth(var_at.y)), 1e-6);
    float fine = clamp(turf.y / px - 0.5, 0.0, 1.0);
    // (where the mowing is, here: an edge strays slowly and far and, across that, quicker and
    // less, more in some places than in others, and neither the way the bands run)
    vec2 bend = vec2(0.0);
    if (turf.x < 6.5) { // (plain has no edges to stray)
        vec2 slow = noise2(vec2(dot(var_at, vec2(0.8, 0.6)), dot(var_at, vec2(-0.6, 0.8))) / 4.3) - 0.5;
        vec2 quick = noise2(vec2(dot(var_at, vec2(0.6, -0.8)), dot(var_at, vec2(0.8, 0.6))) / 1.15 + 7.7) - 0.5;
        bend = (slow + quick * (0.5 + 0.7 * slow.y)) * STRAY;
    }
    vec2 tuft = fine > 0.0 ? noise2(var_at / (turf.y * TUFT)) - 0.5 : vec2(0.0);
    vec2 way;
    float k = mown(var_at + bend + tuft * (RAG * fine), way);
    vec3 green = mix(grass.rgb, mow.rgb, k);
    float shade = 0.0;
    if (fine > 0.0) {
        // (fibres lying along the mowing, and the tufts, which were looked up for the edge)
        vec2 q = vec2(dot(var_at, vec2(way.y, -way.x)) / turf.y, dot(var_at, way) / turf.z);
        if (turf.x > 4.5 && turf.x < 5.5) {
            // (rings: the fibres lie round the ring they are in, each as long as anywhere
            // else. Measured along the ring's middle, or they would be one unbroken line
            // right round, like the grooves of a record)
            float wide;
            vec2 c = ringed(var_at, wide);
            float r = length(c);
            q = vec2(r / turf.y, atan(c.y, c.x) * max(floor(r / wide + 0.5), 0.5) * wide / turf.z);
        }
        shade += ((noise(q) - 0.5) * 0.6 + (tuft.x + tuft.y) * 0.2) * GRAIN * fine;
    }
    green *= 1.0 + shade;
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
    if (zones.z > 0.0 || zones.w > 0.0) {
        // (for testing: how near a loose ball he goes to by himself, and how near he is run at it: main/match_mode.lua)
        float d = length(var_at - zones.xy);
        float w = max(fwidth(d), 1e-5);
        float half_w = max(0.007, w);
        if (zones.z > 0.0) {
            col = mix(col, vec3(1.0), (1.0 - smoothstep(half_w, half_w + w, abs(d - zones.z))) * 0.85);
        }
        if (zones.w > 0.0) {
            col = mix(col, vec3(0.25, 0.9, 1.0), (1.0 - smoothstep(half_w, half_w + w, abs(d - zones.w))) * 0.9);
        }
    }
    if (funnel.z > 0.0) {
        // (for testing: the funnel your man's tap looks for a man in, and the man it would go to: main/match_mode.lua)
        vec2 r = var_at - funnel.xy;
        float d = length(r);
        float w = max(fwidth(d), 1e-5);
        float half_w = max(0.007, w);
        float along = dot(r, funnel_to.xy);
        float side = abs(r.x * funnel_to.y - r.y * funnel_to.x);
        float sn = sqrt(max(0.0, 1.0 - funnel.w * funnel.w));
        float e = side * funnel.w - along * sn;                     // how far outside its edge (inside: below 0)
        float within = (1.0 - smoothstep(-w, w, e)) * (1.0 - smoothstep(funnel.z - w, funnel.z + w, d));
        float edge = (1.0 - smoothstep(half_w, half_w + w, abs(e))) * step(0.0, along + side) * (1.0 - smoothstep(funnel.z - w, funnel.z + w, d));
        float arc = (1.0 - smoothstep(half_w, half_w + w, abs(d - funnel.z))) * (1.0 - smoothstep(-w, w, e));
        col = mix(col, vec3(1.0), within * 0.10);
        col = mix(col, vec3(1.0), max(edge, arc) * 0.7);
        float td = length(var_at - funnel_to.zw);
        float tr = marker.w * 1.45;
        float tw = max(fwidth(td), 1e-5);
        float thick = max(0.02, 2.0 * tw);
        col = mix(col, vec3(0.25, 0.9, 1.0), (1.0 - smoothstep(thick, thick + tw, abs(td - tr))) * 0.95);
        // (the man THRU would go to: an orange ring outside the blue, so both show round one man)
        float hd = length(var_at - funnel_thru.xy);
        float hr = marker.w * 1.85;
        float hw = max(fwidth(hd), 1e-5);
        float hthick = max(0.02, 2.0 * hw);
        col = mix(col, vec3(1.0, 0.55, 0.1), (1.0 - smoothstep(hthick, hthick + hw, abs(hd - hr))) * 0.95);
    }
    out_fragColor = vec4(col, 1.0);
}
