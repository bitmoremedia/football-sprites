#version 140

// The mesh of a net: white cords every net.x metres both ways across the piece, each
// net.y metres to either side of its middle, net.z of the way to solid. Between the cords
// there is nothing: the piece is drawn after the figures, blended, and hides nothing.

in highp vec3 var_at;
in mediump vec3 var_face;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 net;
};

// how much of a cord is here, t along one way across the piece
float cord(float t)
{
    float d = abs(fract(t / net.x + 0.5) - 0.5) * net.x;
    float w = max(fwidth(t), 1e-5);
    // (a cord thinner than a pixel is drawn a pixel wide and that much fainter)
    float half_width = max(net.y, 0.5 * w);
    return (1.0 - smoothstep(half_width - 0.5 * w, half_width + 0.5 * w, d)) * min(1.0, net.y / (0.5 * w));
}

void main()
{
    // the two ways across this piece: the two the piece does not face
    vec3 f = abs(var_face);
    vec2 at = f.x > 0.5 ? var_at.yz : (f.y > 0.5 ? var_at.xz : var_at.xy);
    float k = max(cord(at.x), cord(at.y));
    out_fragColor = vec4(0.96, 0.97, 0.95, k * net.z);
}
