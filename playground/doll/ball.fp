#version 140

// The ball: the football tools/export_engine.py makes (twelve dark five-sided panels on
// white, their seams true arcs), in the two flat tones of doll/doll.fp. The panels are
// painted here, not read from the mesh, so that a ball that is turning can be painted as
// an eye or a camera has it: over the turn it makes while the picture is taken, its
// panels are smeared round its axis. Slowly turning it is sharp; quickly, it is bands
// about its axis and a steady spot at each end of it, and no two pictures of it can
// seem to turn the wrong way.

in mediump vec3 var_normal;
in mediump vec3 var_local;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 light;        // as doll/doll.fp
    mediump vec4 colours[16];  // white lit, white in shade, dark lit, dark in shade
    mediump vec4 spin;         // xyz: its axis (the mesh's axes) times the angle it turns through in the picture, radians
};

const float G = 1.6180340;      // the golden ratio: the panels' middles are the corners (0, 1, G), turned about
const float IG = 0.6180340;
const float KV = 0.5257311;     // 1 / sqrt(1 + G * G)
const float KF = 0.5926683;     // 1.0265315 / sqrt(3): where a panel's edge is, between a corner and the faces round it
const int N = 12;               // places along the turn that are looked at

// More than 0 inside a dark panel, less outside: how much nearer its panel's middle a place
// is than the middle of the nearest white one (worked out against the mesh: the same edges).
float panel(vec3 p)
{
    vec3 a = abs(p);
    float v = max(max(a.x + G * a.y, a.y + G * a.z), a.z + G * a.x) * KV;
    float f = max(max(a.x + a.y + a.z, a.y * IG + G * a.x), max(a.z * IG + G * a.y, a.x * IG + G * a.z)) * KF;
    return v - f;
}

void main()
{
    vec3 n = normalize(var_normal);
    float v = dot(n, light.xyz) - light.w;
    float lit = clamp(v / max(fwidth(v), 1e-6) + 0.5, 0.0, 1.0);

    vec3 p = normalize(var_local);
    float d = panel(p);
    float w = max(fwidth(d), 1e-5);
    float dark = clamp(d / w + 0.5, 0.0, 1.0);
    float angle = length(spin.xyz);
    if (angle > 0.02)
    {
        vec3 k = spin.xyz / angle;
        vec3 across = cross(k, p);
        vec3 along = k * dot(k, p);
        vec3 out_ = p - along;
        // (each place's edge is as soft as the turn to the next place is long, so the places
        // run into one another and no lines of them show)
        float soft = max(w, angle / float(N) * length(out_) * 1.2);
        dark = 0.0;
        for (int i = 0; i < N; i++)
        {
            float t = angle * ((float(i) + 0.5) / float(N) - 0.5);
            dark += clamp(panel(along + out_ * cos(t) + across * sin(t)) / soft + 0.5, 0.0, 1.0);
        }
        dark /= float(N);
    }
    vec3 white = mix(colours[1].rgb, colours[0].rgb, lit);
    vec3 black = mix(colours[3].rgb, colours[2].rgb, lit);
    out_fragColor = vec4(mix(white, black, dark), 1.0);
}
