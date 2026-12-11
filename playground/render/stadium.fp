#version 140

// The stadium in the footballer's look (doll/doll.fp): each colour in two flat tones, lit or in
// shade, by its face's turn against the same light, fixed to the camera. Its faces are all
// flat, so the turn is worked out from how the place changes across the screen: no normals
// to make or to send. light.w is where the shade begins: higher than the footballer's, so
// that a stand's tops are lit and its fronts (and the fans' faces) are in shade.

in highp vec3 var_eye;
in highp float var_slot;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 light;        // xyz: towards the light, camera space; w: below this, shade
    mediump vec4 shade;        // what the shade tone is of the lit
    mediump vec4 colours[36];  // per slot (play/stadium.lua SLOTS): the lit tone
};

void main()
{
    highp vec3 n = normalize(cross(dFdx(var_eye), dFdy(var_eye)));
    n = n.z < 0.0 ? -n : n;    // (the side of it that is seen)
    float lit = step(light.w, dot(n, light.xyz));
    // (a ramp's slot has its place between it and the next as its fraction: play/stadium.lua SLOTS)
    int i = int(floor(var_slot + 0.0005));
    vec3 c = mix(colours[i].rgb, colours[min(i + 1, 35)].rgb, clamp(var_slot - float(i), 0.0, 1.0));
    out_fragColor = vec4(c * mix(shade.rgb, vec3(1.0), lit), 1.0);
}
