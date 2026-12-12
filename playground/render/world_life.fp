#version 140

// The moving things in the world beyond the stadium (world_life.vp): a picture of the sheet,
// render/world_life.png (tools/world/sprites.py), read a pixel at a time. A MARK pixel (pure
// magenta) takes the mover's tint (a car's paint, a fan's shirt); a SHADOW pixel is black
// that lets some of what is under it through. As render/world.fp draws the map's own pixels,
// each is a hard-edged square whatever the zoom, smoothed over about a screen pixel only where
// it meets the next (here, past the picture's edge, its clear border), so a mover's pixels are
// the same size as the map's and none is blurred. Drawn premultiplied: (rgb a, a).
//
// A CLOUD'S SHADOW (mode 2) is its density (the sheet's alpha), read smoothly and laid flat on
// the ground's own pixel grid: each cell of the grid (cloud.y of level 1's pixels: those of the
// level that shows most) is in its shadow or not, by an ordered dither of the density there.
// So its edge is soft, and still in hard pixels, which stay where they are as it drifts over.

in highp vec2 var_uv;
in highp vec4 var_box;
in mediump vec4 var_tint;
in highp vec2 var_pic;
in mediump float var_mode;

out vec4 out_fragColor;

uniform lowp sampler2D sheet;

uniform fs_uniforms
{
    highp vec4 cloud_look; // x: level 1's pixels a cloud's pixel; y: the dither's cell; z: a cloud shadow's darkness; w: a shadow's
};

// a pixel of the sheet, as it is there (none past the picture's box)
vec4 raw(ivec2 t)
{
    if (float(t.x) < var_box.x || float(t.y) < var_box.y || float(t.x) >= var_box.z || float(t.y) >= var_box.w) {
        return vec4(0.0);
    }
    // (a picture built into the game is turned upside down as it is made a texture: its rows from the bottom)
    return texelFetch(sheet, ivec2(t.x, textureSize(sheet, 0).y - 1 - t.y), 0);
}

// a pixel of the picture, premultiplied: its MARK in the tint, or all of it a shadow (mode 1)
vec4 texel(ivec2 t)
{
    vec4 c = raw(t);
    if (var_mode > 0.5) {
        return vec4(0.0, 0.0, 0.0, c.a > 0.0 ? cloud_look.w : 0.0);
    }
    if (c.a > 0.99 && c.r > 0.99 && c.b > 0.99 && c.g < 0.01) {
        return vec4(var_tint.rgb, 1.0);
    }
    return vec4(c.rgb * c.a, c.a);
}

// the picture at u (the sheet's pixels), smoothed only at its pixels' edges; fw: how many of
// them a screen pixel covers
vec4 picture(highp vec2 u, highp vec2 fw)
{
    if (fw.x > 1.0 || fw.y > 1.0) {
        // (pixels smaller than the screen's: four of the screen pixel's own points)
        highp vec2 q = fw * 0.25;
        return 0.25 * (texel(ivec2(floor(u + vec2(-q.x, -q.y)))) + texel(ivec2(floor(u + vec2(q.x, -q.y))))
            + texel(ivec2(floor(u + vec2(-q.x, q.y)))) + texel(ivec2(floor(u + vec2(q.x, q.y)))));
    }
    highp vec2 t = floor(u);
    highp vec2 f = u - t;
    ivec2 i = ivec2(t);
    vec4 c00 = texel(i);
    highp vec2 d = min(f, 1.0 - f);
    highp vec2 w = clamp(0.5 - d / max(fw, vec2(1e-5)), 0.0, 0.5);
    if (w.x <= 0.0 && w.y <= 0.0) {
        return c00;
    }
    ivec2 side = ivec2(f.x < 0.5 ? -1 : 1, f.y < 0.5 ? -1 : 1);
    vec4 c10 = w.x > 0.0 ? texel(i + ivec2(side.x, 0)) : c00;
    vec4 c01 = w.y > 0.0 ? texel(i + ivec2(0, side.y)) : c00;
    vec4 c11 = (w.x > 0.0 && w.y > 0.0) ? texel(i + side) : (w.x > 0.0 ? c10 : c01);
    return mix(mix(c00, c10, w.x), mix(c01, c11, w.x), w.y);
}

// a cloud's density at u (the sheet's pixels), read smoothly
highp float density(highp vec2 u)
{
    highp vec2 p = u - 0.5;
    highp vec2 t = floor(p);
    highp vec2 f = p - t;
    ivec2 i = ivec2(t);
    highp float a = mix(raw(i).a, raw(i + ivec2(1, 0)).a, f.x);
    highp float b = mix(raw(i + ivec2(0, 1)).a, raw(i + ivec2(1, 1)).a, f.x);
    return mix(a, b, f.y);
}

// an ordered dither's threshold for a cell (4 by 4, 0 to 1)
highp float bayer2(highp vec2 a)
{
    a = floor(a);
    return fract(dot(a, vec2(0.5, a.y * 0.75)));
}
highp float bayer4(highp vec2 a)
{
    return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

void main()
{
    // (worked out before anything is left out, where every pixel of four has it)
    highp vec2 fw = fwidth(var_uv);
    if (var_uv.x > var_box.z || var_uv.y > var_box.w) {
        discard;
    }
    if (var_mode > 1.5) {
        highp float cell = cloud_look.y;
        highp vec2 c = floor(var_pic / cell);
        highp vec2 mid = (c + 0.5) * cell;
        // (sharpened: a flat shadow with a fringe a few cells wide, dithered)
        highp float d = clamp((density(var_uv + (mid - var_pic) / cloud_look.x) - 0.5) * 5.0 + 0.5, 0.0, 1.0);
        if (d <= bayer4(c) * 0.94 + 0.03) {
            discard;
        }
        out_fragColor = vec4(0.0, 0.0, 0.0, cloud_look.z * var_tint.a);
        return;
    }
    vec4 col = picture(var_uv, fw) * var_tint.a;
    if (col.a <= 0.0) {
        discard;
    }
    out_fragColor = col;
}
