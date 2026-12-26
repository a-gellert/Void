#version 140

in highp vec4 var_position;
in mediump vec3 var_normal;
in mediump vec2 var_texcoord0;
in mediump vec4 var_light;
in highp vec3 var_local;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 skin_offset; // xy: palette cell, z: animated premium finish (data/ships_db.lua)
    highp vec4 fx_time;       // x: seconds, shared by all models
};

// Premium finishes repaint the hull and return light added on top.
vec3 finish(float kind, float edge, inout vec3 paint)
{
    float lum = dot(paint, vec3(0.30, 0.59, 0.11));
    float t = fx_time.x;
    vec3 p = var_local;
    if (kind < 1.5) {            // prism: film colours slide with the angle of view
        float h = p.z * 0.13 + p.x * 0.09 + edge * 0.85 + t * 0.13;
        vec3 film = 0.56 + 0.44 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67)));
        paint = mix(paint, film, 0.78) * (0.52 + 0.62 * lum);
        return film * 0.10;
    }
    if (kind < 2.5) {            // magma: dark crust, glowing cracks
        float n = sin(p.x * 2.1 + sin(p.z * 1.6 + t * 0.6) * 1.5) * sin(p.z * 2.6 - t * 0.45 + sin(p.y * 3.0 + p.x) * 1.2);
        float crack = 1.0 - smoothstep(0.02, 0.20, abs(n));
        paint = paint * 0.55 + vec3(0.10, 0.025, 0.03);
        return mix(vec3(0.95, 0.16, 0.02), vec3(1.0, 0.78, 0.22), crack) * crack * (0.80 + 0.25 * sin(t * 2.6 + p.z));
    }
    if (kind < 3.5) {            // aurora: green and violet curtains
        float w = 0.5 + 0.5 * sin(p.z * 0.85 + sin(p.x * 1.2 + t) * 0.9 - t * 1.3);
        float v = 0.5 + 0.5 * sin(p.x * 0.8 - t * 0.7 + 1.7);
        vec3 sky = mix(vec3(0.05, 0.20, 0.38), mix(vec3(0.14, 1.0, 0.68), vec3(0.62, 0.30, 1.0), v), w);
        paint = sky * (0.66 + 0.50 * lum);
        return sky * w * 0.26;
    }
    // gold: polished plates with a running glint
    paint = mix(vec3(0.58, 0.30, 0.05), vec3(1.0, 0.80, 0.30), clamp(lum * 1.15, 0.0, 1.0));
    float glint = pow(max(0.0, sin((p.x + p.z) * 0.42 - t * 1.9)), 22.0);
    return vec3(1.0, 0.92, 0.66) * (glint * 0.85 + edge * edge * 0.18);
}

void main()
{
    // Shift UV for 24 hull skins; glTF V=0 is top, so moving down rows subtracts V in GL space
    vec2 uv = vec2(var_texcoord0.x + skin_offset.x, var_texcoord0.y - skin_offset.y);
    vec4 base = texture(tex0, uv);
    // Tint below 1 darkens (cloak, hangar lighting); above 1 is reserved for
    // the additive hit flash further down.

    // Defold flips V on glTF import: palette rows count from the top of the image.
    float row = floor((1.0 - var_texcoord0.y) * 16.0);
    float col = floor(var_texcoord0.x * 16.0);
    vec3 finish_light = vec3(0.0);
    if (skin_offset.z > 0.5 && row < 6.0) {
        finish_light = finish(skin_offset.z, 1.0 - abs(normalize(var_normal).z), base.rgb) * min(tint.rgb, vec3(1.0));
    }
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

    vec3 shadow = base.rgb * vec3(0.62, 0.60, 0.88) + vec3(0.035, 0.035, 0.085);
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
    float outline = smoothstep(0.70, 0.88, edge);
    vec3 ink = vec3(0.025, 0.035, 0.090);
    surf = mix(surf, ink, outline * 0.82);

    float rim = smoothstep(0.40, 0.70, edge) * (1.0 - outline);
    surf += vec3(0.10, 0.82, 1.0) * rim * (0.34 + 0.46 * mid_mask);

    // Neon accents baked into the 4th cell of every hull skin (wing tips,
    // engine strips, antenna tips).
    float accent = (row < 6.0 && mod(col, 4.0) > 2.5) ? 1.0 : 0.0;
    if (skin_offset.z > 0.5) accent *= 0.25;
    vec3 accent_glow = base.rgb * accent * 1.35;

    // --- Emissive palette rows 14-15 (engines, windows, crystals) ---------
    float emissive = step(13.5, row);
    vec3 glow = base.rgb * 2.15 + vec3(0.10) * base.rgb;
    vec3 lit = mix(surf, glow, emissive);
    lit += accent_glow * (1.0 - emissive) + finish_light;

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
