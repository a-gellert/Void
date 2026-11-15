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
};

void main()
{
    // Shift UV for 24 hull skins; glTF V=0 is top, so moving down rows subtracts V in GL space
    vec2 uv = vec2(var_texcoord0.x + skin_offset.x, var_texcoord0.y - skin_offset.y);
    vec4 base = texture(tex0, uv);

    vec3 n = normalize(var_normal);
    vec3 l = normalize(var_light.xyz);
    vec3 view_dir = normalize(-var_position.xyz);

    // Directional sunlight from the system's distant star. Kept below 1.0 so
    // bright hulls retain detail instead of clipping to flat white.
    float ndl = max(dot(n, l), 0.0);
    vec3 key_sun = vec3(1.18, 1.08, 0.94) * ndl * 0.82;

    // Cool rim/fill from the opposite side of the sky gives hulls a second
    // readable edge and separates them from the dark asteroid silhouettes.
    vec3 fill_dir = normalize(vec3(-l.x, -0.25, -l.z));
    float ndf = max(dot(n, fill_dir), 0.0);
    vec3 fill_light = vec3(0.07, 0.12, 0.21) * ndf;

    // Two-lobe specular: a tight metallic glint plus a broader painted sheen.
    vec3 h = normalize(l + view_dir);
    float ndh = max(dot(n, h), 0.0);
    float spec_tight = pow(ndh, 64.0) * (0.24 + 0.20 * ndl);
    float spec_broad = pow(ndh, 10.0) * 0.06 * (0.4 + 0.6 * ndl);
    vec3 spec_color = vec3(1.0, 0.96, 0.90) * (spec_tight + spec_broad);

    // Two-tone cosmic ambient light (soft warm zenith, deep cool space nadir)
    float hemi = clamp(n.y * 0.5 + 0.5, 0.0, 1.0);
    vec3 ambient = mix(vec3(0.13, 0.16, 0.24), vec3(0.22, 0.26, 0.35), hemi);

    // Atmospheric / void rim Fresnel glow outlining the ship contours
    float rim = pow(1.0 - max(dot(n, view_dir), 0.0), 3.0);
    vec3 rim_glow = vec3(0.34, 0.62, 1.0) * (rim * 0.24);

    // Emissive rows on palette_256 (rows 14-15: v >= 14/16 = 0.875) for engine exhausts & lights
    float is_emissive = step(0.85, var_texcoord0.y);

    vec3 lighting = ambient + key_sun + fill_light + spec_color + rim_glow + vec3(skin_offset.z);
    lighting = mix(lighting, vec3(1.34, 1.31, 1.27), is_emissive);

    // High-energy hit flash
    vec3 flash = max(tint.rgb - vec3(1.0), vec3(0.0)) * 0.90;
    vec3 lit = base.rgb * min(tint.rgb, vec3(1.0)) * lighting + flash;

    // Distance haze: far rocks and landmarks lose contrast and sink into the
    // nebula without expensive post-processing.
    float depth = clamp((-var_position.z - 130.0) / 820.0, 0.0, 1.0);
    lit *= mix(1.0, 0.66, depth * depth);

    // Soft Reinhard shoulder: prevents neon hulls, planets and stations from
    // bleaching to pure white while preserving specular sparkle.
    lit = lit / (lit + vec3(0.80)) * 1.12;

    out_fragColor = vec4(lit, base.a * tint.w);
}
