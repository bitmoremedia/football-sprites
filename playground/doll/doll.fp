#version 140

// The look of tools/sprite.py: each colour in two flat tones, lit or in shade, decided by
// the surface normal against a light fixed to the camera. No outline, no gradients. The
// edge between the tones is blended over one pixel.

in mediump vec3 var_normal;
in mediump float var_slot;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 light;        // xyz: towards the light, camera space; w: below this, shade
    mediump vec4 colours[16];  // per slot: the lit tone, then the shade tone
};

void main()
{
    vec3 n = normalize(var_normal);
    float v = dot(n, light.xyz) - light.w;
    float lit = clamp(v / max(fwidth(v), 1e-6) + 0.5, 0.0, 1.0);
    int i = int(var_slot + 0.5) * 2;
    out_fragColor = vec4(mix(colours[i + 1].rgb, colours[i].rgb, lit), 1.0);
}
