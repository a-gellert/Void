#version 140

in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
};

void main()
{
    vec4 base = texture(tex0, var_texcoord0);

    // Star billboards use cell-corner UVs, so the fractional position inside a
    // palette cell gives us a cheap procedural 4-point flare. Big stars read as
    // comic sparkles, tiny ones stay crisp points.
    vec2 f = fract(var_texcoord0 * 16.0) * 2.0 - 1.0;
    vec2 a = abs(f);

    float core = pow(max(1.0 - length(f), 0.0), 3.2);
    float spike_h = max(0.0, 1.0 - a.y * 14.0) * pow(max(0.0, 1.0 - a.x), 2.2);
    float spike_v = max(0.0, 1.0 - a.x * 14.0) * pow(max(0.0, 1.0 - a.y), 2.2);
    vec2 d = vec2((f.x + f.y) * 0.7071, (f.x - f.y) * 0.7071);
    vec2 ad = abs(d);
    float diag = max(0.0, 1.0 - ad.y * 18.0) * pow(max(0.0, 1.0 - ad.x), 3.0) * 0.45;

    float shape = clamp(core * 1.30 + (spike_h + spike_v) * 0.85 + diag, 0.0, 1.0);
    float lum = max(base.r, max(base.g, base.b));

    // Keep a minimum halo so distant stars still register over the nebula.
    float alpha = clamp(shape * (0.72 + lum * 0.40) * tint.w, 0.0, 1.0);
    vec3 colour = base.rgb * tint.rgb * 1.85 + vec3(core * core * 0.55);
    out_fragColor = vec4(colour, alpha);
}
