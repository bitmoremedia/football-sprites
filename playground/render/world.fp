#version 140

// The world beyond the stadium: a picture on the ground, a LEVEL, read a texel at a time. A
// level is one byte a texel, a colour number (0: nothing there), and palette is a picture
// 256 texels across of the colours. level1 is the finer, drawn inside its own square;
// level2, four times as far across, is drawn where level1 is not (outside it, and where it
// has nothing). Nothing is drawn inside the hole, where the stadium and its grass are.
//
// A texel is drawn as a hard-edged square whatever the zoom, so that all of them come out
// the same size: only where one texel meets the next is it smoothed, over about a pixel,
// into the texel across that edge (to the side, below or above, and the corner one). So a
// texel two and a half pixels across is not drawn as two pixels in one place and three in
// the next, and none of them is blurred.

in highp vec2 var_at;

out vec4 out_fragColor;

uniform highp sampler2D level1;
uniform highp sampler2D level2;
uniform lowp sampler2D palette;

uniform fs_uniforms
{
    highp vec4 hole;      // half its size across (x) and along (y), about the middle of the pitch
    highp vec4 level1_at; // the level's top left corner, as the game's view sees it (+x, -y), metres a texel, texels across (0: no level)
    highp vec4 level2_at;
};

// a texel's colour, and 1, or 0 where there is nothing (also off the level's edge)
vec4 texel(highp sampler2D level, ivec2 t, int n)
{
    if (t.x < 0 || t.y < 0 || t.x >= n || t.y >= n) {
        return vec4(0.0);
    }
    int i = int(texelFetch(level, t, 0).r * 255.0 + 0.5);
    if (i == 0) {
        return vec4(0.0);
    }
    return vec4(texelFetch(palette, ivec2(i, 0), 0).rgb, 1.0);
}

// the level at the ground's place at; px: how much ground a pixel covers, each way
vec4 read(highp sampler2D level, highp vec4 l, highp vec2 at, highp vec2 px)
{
    int n = int(l.w);
    // (a level is a map seen from above with the pitch's far end up, as the game's view has
    // it: its first row at -y, and its first column at +x, which is on the screen's left)
    highp vec2 u = vec2(l.x - at.x, at.y - l.y) / l.z;
    highp vec2 t = floor(u);
    highp vec2 f = u - t;
    highp vec2 fw = max(px / l.z, vec2(1e-5));
    // (the nearest edge each way, how far off it is in texels, and how much of the texel
    // across it comes in: half at the edge, none a half pixel in)
    ivec2 i = ivec2(t);
    ivec2 side = ivec2(f.x < 0.5 ? -1 : 1, f.y < 0.5 ? -1 : 1);
    highp vec2 d = min(f, 1.0 - f);
    highp vec2 w = clamp(0.5 - d / fw, 0.0, 0.5);
    vec4 c00 = texel(level, i, n);
    vec4 c10 = texel(level, i + ivec2(side.x, 0), n);
    vec4 c01 = texel(level, i + ivec2(0, side.y), n);
    vec4 c11 = texel(level, i + side, n);
    // (blended with their weights in, so that nothing beside something fades into it)
    vec4 a = mix(vec4(c00.rgb * c00.a, c00.a), vec4(c10.rgb * c10.a, c10.a), w.x);
    vec4 b = mix(vec4(c01.rgb * c01.a, c01.a), vec4(c11.rgb * c11.a, c11.a), w.x);
    return mix(a, b, w.y);
}

void main()
{
    // (worked out here, before anything is left out, where every pixel of four has it)
    highp vec2 px = fwidth(var_at);
    if (abs(var_at.x) < hole.x && abs(var_at.y) < hole.y) {
        discard;
    }
    vec4 fine = vec4(0.0);
    if (level1_at.w > 0.0) {
        fine = read(level1, level1_at, var_at, px);
    }
    vec4 col = fine;
    if (fine.a < 0.999 && level2_at.w > 0.0) {
        vec4 coarse = read(level2, level2_at, var_at, px);
        col = fine + coarse * (1.0 - fine.a);
    }
    if (col.a < 0.001) {
        discard;
    }
    out_fragColor = vec4(col.rgb / col.a, 1.0);
}
