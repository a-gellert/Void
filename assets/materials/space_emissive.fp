#version 140

in highp vec4 var_position;
in mediump vec3 var_normal;
in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 glow;
};

void main()
{
    vec4 base = texture(tex0, var_texcoord0);

    // Fresnel edge glow for energy shields, shockwaves, and translucent aura
    vec3 view_dir = normalize(-var_position.xyz);
    float ndv = max(dot(normalize(var_normal), view_dir), 0.0);
    float rim = pow(1.0 - ndv, 2.5);

    // Energy shield / forcefield effect when tint.w is translucent (0.05 < tint.w <= 0.92)
    float is_shield = step(tint.w, 0.92) * step(0.05, tint.w);
    vec3 shield_glow = tint.rgb * (rim * 1.25 * is_shield);
    float alpha = clamp(base.a * tint.w + rim * 0.36 * is_shield, 0.0, 1.0);

    // High-energy laser/plasma bolt hot core boost. The fourth power keeps the
    // white-hot centre thin while the coloured plasma halo stays wide.
    vec3 core = pow(base.rgb, vec3(4.0)) * 0.34;
    vec3 color = base.rgb * tint.rgb * 1.02 + core + shield_glow;

    // Highlight rolloff: bolts and explosion cores stay hot but no longer
    // clip to a flat white disk on screen.
    color = color / (color + vec3(0.98)) * 1.14;
    color *= glow.x;

    out_fragColor = vec4(color, alpha);
}
