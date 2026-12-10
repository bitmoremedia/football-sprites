#version 140

// A shadow on the grass: shade laid over whatever is there (the mowing, the grain, a
// line), so that it darkens the lighter grass and the darker alike. tint is the shade's
// colour and, in w, how much of it there is. The render script lays it once on each bit of
// grass, however many pieces of however many figures lie over that bit.

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 tint;
};

void main()
{
    out_fragColor = tint;
}
