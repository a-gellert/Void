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
    // Tint below 1 darkens (cloak, hangar lighting); above 1 is reserved for
    // the additive hit flash further down.
    base.rgb *= min(tint.rgb, vec3(1.0));

    vec3 n = normalize(var_normal);
    vec3 l = normalize(var_light.xyz);
    vec3 view_dir = normalize(-var_position.xyz);

    float ndl = dot(n, l);
    float ndv = max(dot(n, view_dir), 0.0);
    float edge = 1.0 - ndv;

    // --- 3-step cel shading ------------------------------------------------
    // Hard, readable bands: cool violet shadow, clean base color, hot lit face.
    // Smoothsteps are deliberately narrow so the hull reads as painted planes
    // rather than a plastic gradient.
    float mid_mask = smoothstep(-0.04, 0.09, ndl);
    float high_mask = smoothstep(0.47, 0.59, ndl);

    vec3 shadow = base.rgb * vec3(0.55, 0.50, 0.86) + vec3(0.035, 0.030, 0.085);
    vec3 mid = base.rgb * 0.98;
    vec3 high = mix(base.rgb, vec3(1.0, 0.98, 0.92), 0.26) * 1.10;
    vec3 surf = mix(shadow, mid, mid_mask);
    surf = mix(surf, high, high_mask * 0.72);

    // Nebula bounce keeps the shadow side from going dead black.
    float down = clamp(-n.y * 0.5 + 0.5, 0.0, 1.0);
    surf += vec3(0.05, 0.10, 0.22) * down * (1.0 - mid_mask) * 0.60;

    // --- Ink outline + cyan rim -------------------------------------------
    // A wide grazing-angle ink band reproduces the bold comic contour without
    // a second render pass or extra draw calls.
    float outline = smoothstep(0.38, 0.60, edge);
    vec3 ink = vec3(0.025, 0.035, 0.090);
    surf = mix(surf, ink, outline * 0.96);

    float rim = smoothstep(0.15, 0.38, edge) * (1.0 - outline);
    surf += vec3(0.10, 0.82, 1.0) * rim * (0.34 + 0.46 * mid_mask);

    // Neon accents baked into the 4th cell of every hull skin (wing tips,
    // engine strips, antenna tips).
    float row = floor(var_texcoord0.y * 16.0);
    float col = floor(var_texcoord0.x * 16.0);
    float accent = (row < 6.0 && mod(col, 4.0) > 2.5) ? 1.0 : 0.0;
    vec3 accent_glow = base.rgb * accent * 1.35;

    // --- Emissive palette rows 14-15 (engines, windows, crystals) ---------
    float emissive = step(0.85, var_texcoord0.y);
    vec3 glow = base.rgb * 2.15 + vec3(0.10) * base.rgb;
    vec3 lit = mix(surf, glow, emissive);
    lit += accent_glow * (1.0 - emissive);

    // --- Hit flash / cloak -------------------------------------------------
    vec3 flash = max(tint.rgb - vec3(1.0), vec3(0.0)) * 1.35;
    lit += flash * (0.85 + 0.35 * (1.0 - ndv));

    // --- Distance haze -----------------------------------------------------
    // Landmarks melt into the coloured nebula instead of pure black.
    float depth = clamp((-var_position.z - 150.0) / 900.0, 0.0, 1.0);
    vec3 haze = vec3(0.085, 0.055, 0.200);
    lit = mix(lit, haze, depth * depth * 0.42);

    // Soft highlight knee (keeps neon from clipping to flat white).
    lit = lit * 1.12;
    lit = lit - lit * lit * 0.10;
    lit = clamp(lit, 0.0, 1.0);

    out_fragColor = vec4(lit, base.a * tint.w);
}
