#version 140

in highp vec4 var_position;
in mediump vec3 var_normal;
in mediump vec2 var_texcoord0;
in mediump vec4 var_light;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 skin_offset;
    mediump vec4 body;     // rgb — цвет планеты из темы, w — насколько он перекрывает текстуру
};

void main()
{
    vec2 uv = vec2(var_texcoord0.x + skin_offset.x, var_texcoord0.y - skin_offset.y);
    vec4 base = texture(tex0, uv);

    // One texture serves every arena: its light and dark bands are kept, the colour comes from the theme.
    float lum = dot(base.rgb, vec3(0.30, 0.55, 0.15));
    vec3 bands = mix(body.rgb * body.rgb * 0.55, body.rgb * 1.25 + vec3(0.10), smoothstep(0.12, 0.72, lum));
    base.rgb = mix(base.rgb, bands, body.w);

    vec3 n = normalize(var_normal);
    vec3 l = normalize(var_light.xyz);
    vec3 view_dir = normalize(-var_position.xyz);

    float ndl = max(dot(n, l), 0.0);
    float ndv = max(dot(n, view_dir), 0.0);

    // Sunlit surface, dim night side, Mars-like ambient bounce.
    vec3 ambient = mix(vec3(0.055, 0.065, 0.110), vec3(0.16, 0.17, 0.26), clamp(n.y * 0.5 + 0.5, 0.0, 1.0));
    vec3 key_sun = vec3(1.22, 1.12, 0.98) * ndl * 1.02;
    vec3 surface = base.rgb * (ambient + key_sun);

    // Atmospheric halo hugging the lit limb. tint.rgb is the theme atmosphere colour.
    float rim = pow(1.0 - ndv, 2.15);
    float lit_side = smoothstep(-0.15, 0.55, dot(n, l));
    vec3 halo = tint.rgb * (rim * (0.18 + 0.72 * lit_side) * 1.05);

    // A very faint night-side airglow keeps the dark limb readable against the nebula.
    halo += tint.rgb * rim * (1.0 - lit_side) * 0.12;

    vec3 colour = surface + halo;
    colour = colour / (colour + vec3(0.60)) * 1.26;

    out_fragColor = vec4(colour, base.a * tint.w);
}
