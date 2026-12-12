#version 140

// The world beyond the stadium (world/world.lua, world/zoom.lua): a picture on the ground, a
// LEVEL of the place, read a texel at a time. A level is one byte a texel, a colour number
// (0: nothing there), and palette is a picture 256 texels across of the colours. Two levels
// are read: base, which covers the whole picture, and fine, the next finer, inside its own
// square and drawn over it look.x of the way (it fades out as its texels shrink under a
// screen pixel, so nothing shimmers). Where both have nothing, and past the base's square:
// space, near black with a few stars; or, while the base is only standing in for a level
// not yet arrived, the colour of land (look.y). Nothing is drawn in the hole, where the
// grass is (the stands then hide the world wherever they stand); with no hole (hole.x 0)
// the whole picture is the world.
//
// The map is true-shaped on the screen (world/zoom.lua, THE MAP'S STRETCH): the camera draws
// a metre of ground along the pitch hole.z of a metre up the screen, so the level is read at
// the ground's place with y times hole.z (map metres). The hole stays on the ground, where
// the 3D stadium is.
//
// A texel is drawn as a hard-edged square whatever the zoom, so that all of them come out
// the same size: only where one texel meets the next is it smoothed, over about a pixel,
// into the texel across that edge (to the side, below or above, and the corner one). So a
// texel two and a half pixels across is not drawn as two pixels in one place and three in
// the next, and none of them is blurred. Most pixels are further than that from an edge, and
// take one colour number and one colour.

in highp vec2 var_at;

out vec4 out_fragColor;

uniform highp sampler2D fine;
uniform highp sampler2D base;
uniform lowp sampler2D palette;

uniform fs_uniforms
{
    highp vec4 hole;    // half its size across (x) and along (y), about the middle of the pitch (0: no hole); z: the map's stretch, k
    highp vec4 fine_at; // a level's top left corner as the game's view sees it (+x, -y), metres a texel, texels across (0: none)
    highp vec4 base_at;
    highp vec4 look;    // x: how much of fine shows; y: past the base, -1 space, or land's colour number (0: a plain one); z: seconds; w: a star's size in pixels
};

const vec3 SPACE = vec3(0.016, 0.02, 0.045);
const vec3 LAND = vec3(0.24, 0.26, 0.25);   // (render/ground.fp's OUTSIDE)

// a texel's colour number (0 off the level's edge)
int number(highp sampler2D level, ivec2 t, int n)
{
    if (t.x < 0 || t.y < 0 || t.x >= n || t.y >= n) {
        return 0;
    }
    return int(texelFetch(level, t, 0).r * 255.0 + 0.5);
}

// a colour number's colour, with 1, or nothing
vec4 colour(int i)
{
    if (i == 0) {
        return vec4(0.0);
    }
    return vec4(texelFetch(palette, ivec2(i, 0), 0).rgb, 1.0);
}

// the level at the ground's place at (premultiplied: rgb times how much of it there is); px:
// how much ground a pixel covers, each way
vec4 read(highp sampler2D level, highp vec4 l, highp vec2 at, highp vec2 px)
{
    int n = int(l.w);
    // (a level is a map seen from above with the pitch's far end up, as the game's view has
    // it: its first row at -y, and its first column at +x, which is on the screen's left)
    highp vec2 u = vec2(l.x - at.x, at.y - l.y) / l.z;
    highp vec2 t = floor(u);
    highp vec2 f = u - t;
    highp vec2 fw = max(px / l.z, vec2(1e-5));
    if (fw.x > 1.0 || fw.y > 1.0) {
        // (texels smaller than a pixel, as the last level's are with the globe on a small
        // screen: four of the pixel's own points, so that a thin line does not come and go)
        highp vec2 q = fw * 0.25;
        return 0.25 * (colour(number(level, ivec2(floor(u + vec2(-q.x, -q.y))), n)) + colour(number(level, ivec2(floor(u + vec2(q.x, -q.y))), n))
            + colour(number(level, ivec2(floor(u + vec2(-q.x, q.y))), n)) + colour(number(level, ivec2(floor(u + vec2(q.x, q.y))), n)));
    }
    ivec2 i = ivec2(t);
    int c00 = number(level, i, n);
    // (the nearest edge each way, how far off it is in texels, and how much of the texel
    // across it comes in: half at the edge, none a half pixel in)
    highp vec2 d = min(f, 1.0 - f);
    highp vec2 w = clamp(0.5 - d / fw, 0.0, 0.5);
    if (w.x <= 0.0 && w.y <= 0.0) {
        return colour(c00);
    }
    ivec2 side = ivec2(f.x < 0.5 ? -1 : 1, f.y < 0.5 ? -1 : 1);
    int c10 = w.x > 0.0 ? number(level, i + ivec2(side.x, 0), n) : c00;
    int c01 = w.y > 0.0 ? number(level, i + ivec2(0, side.y), n) : c00;
    int c11 = (w.x > 0.0 && w.y > 0.0) ? number(level, i + side, n) : (w.x > 0.0 ? c10 : c01);
    if (c10 == c00 && c01 == c00 && c11 == c00) {
        return colour(c00);
    }
    vec4 a = mix(colour(c00), colour(c10), w.x);
    vec4 b = mix(colour(c01), colour(c11), w.x);
    return mix(a, b, w.y);
}

highp float hash(highp vec2 p)
{
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// space: a star here and there, fixed on the screen as stars far off are
vec3 space()
{
    highp vec2 cell = floor(gl_FragCoord.xy / look.w);
    highp float h = hash(cell);
    if (h < 0.9975) {
        return SPACE;
    }
    highp float b = hash(cell + vec2(17.0, 31.0));
    return mix(SPACE, vec3(0.85, 0.88, 1.0), 0.35 + 0.65 * b);
}

void main()
{
    // (the map's place: y times k. Worked out here, before anything is left out, where
    // every pixel of four has it)
    highp vec2 at = vec2(var_at.x, var_at.y * hole.z);
    highp vec2 px = fwidth(at);
    if (hole.x > 0.0 && abs(var_at.x) < hole.x && abs(var_at.y) < hole.y) {
        discard;
    }
    vec4 col = vec4(0.0);
    if (look.x > 0.0) {
        col = read(fine, fine_at, at, px) * look.x;
    }
    if (col.a < 0.999 && base_at.w > 0.0) {
        col += read(base, base_at, at, px) * (1.0 - col.a);
    }
    if (col.a < 0.999) {
        vec3 past = look.y < 0.0 ? space() : (look.y > 0.5 ? texelFetch(palette, ivec2(int(look.y + 0.5), 0), 0).rgb : LAND);
        col.rgb += past * (1.0 - col.a);
    }
    out_fragColor = vec4(col.rgb, 1.0);
}
