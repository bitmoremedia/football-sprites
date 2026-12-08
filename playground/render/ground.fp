#version 140

// Grass mown in squares, two tones of the playground's green: something for the eye to
// measure a moving ball against. mow.w is the side of a square in metres.

in highp vec2 var_at;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 grass;
    mediump vec4 mow;
};

// 0 in one band and 1 in the next, along one direction, soft over about a pixel
float bands(float t)
{
    float f = abs(fract(t * 0.5) - 0.5) * 2.0;
    float w = max(fwidth(t), 1e-5);
    return smoothstep(0.5 - w, 0.5 + w, f);
}

void main()
{
    float a = bands(var_at.x / mow.w);
    float b = bands(var_at.y / mow.w);
    float k = a + b - 2.0 * a * b;
    out_fragColor = vec4(mix(grass.rgb, mow.rgb, k), 1.0);
}
