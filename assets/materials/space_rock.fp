#version 140

// Камень: двухцветные слои породы, светящиеся жилы и цветной контровой свет.
// Цвета приходят из темы арены (data/arenas_db.lua), палитра даёт только тон граней.
in highp vec4 var_position;
in mediump vec3 var_normal;
in mediump vec2 var_texcoord0;
in mediump vec4 var_light;
in highp vec3 var_local;
in mediump vec3 var_local_normal;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 rock;     // rgb — основная порода, w — сила жил
    mediump vec4 rock2;    // rgb — второй слой, w — номер камня (сдвиг рисунка)
    mediump vec4 glow;     // rgb — кристаллы, жилы и край, w — масштаб рисунка
    highp vec4 fx_time;    // x — секунды, общие на весь проход
};

void main()
{
    vec4 base = texture(tex0, var_texcoord0);
    float lum = dot(base.rgb, vec3(0.30, 0.55, 0.15));
    // Defold переворачивает V при импорте glTF: ряд палитры считается от верха.
    float emissive = step(0.85, 1.0 - var_texcoord0.y);

    highp float seed = rock2.w;
    highp vec3 p = var_local * glow.w;

    // --- Слои породы -------------------------------------------------------
    float warp = sin(p.x * 2.7 + seed) * 0.55 + sin(p.z * 3.4 - seed * 1.3) * 0.45;
    float band = sin(p.y * 4.2 + warp * 1.7 + seed);
    float strata = smoothstep(-0.12, 0.12, band) * 0.82;
    float thin = smoothstep(0.90, 0.96, band);
    vec3 ore = mix(rock.rgb, rock2.rgb, strata);
    ore = mix(ore, ore * 1.35 + vec3(0.05), thin);

    // Плоские нормали дают каждой грани свой тон: камень читается как скол.
    float facet = dot(normalize(var_local_normal), vec3(0.42, 0.78, -0.46)) * 0.5 + 0.5;
    ore *= 0.42 + lum * 0.95 + facet * 0.36;

    // --- Свет: три ступени, тень уходит в цвет неба -----------------------
    vec3 n = normalize(var_normal);
    vec3 l = normalize(var_light.xyz);
    vec3 v = normalize(-var_position.xyz);
    float ndl = dot(n, l);
    float edge = 1.0 - max(dot(n, v), 0.0);
    float mid_mask = smoothstep(-0.10, 0.10, ndl);
    float high_mask = smoothstep(0.42, 0.58, ndl);
    vec3 shadow = ore * vec3(0.46, 0.42, 0.74) + glow.rgb * 0.045;
    vec3 high = mix(ore, vec3(1.0, 0.96, 0.88), 0.22) * 1.18;
    vec3 surf = mix(shadow, ore, mid_mask);
    surf = mix(surf, high, high_mask * 0.80);

    // --- Жилы: сеть тонких линий, собранная в пятна -----------------------
    float f = sin(p.x * 4.3 + sin(p.y * 3.1 + seed) * 1.3)
            + sin(p.z * 4.9 + sin(p.x * 2.3 - seed) * 1.1)
            + sin(p.y * 3.7 + seed * 0.7);
    float patches = smoothstep(-0.15, 0.55, sin(p.x * 1.7 + seed * 2.1) + sin(p.y * 1.9 - seed) * 0.8 + sin(p.z * 1.5) * 0.5);
    float vein = (1.0 - smoothstep(0.05, 0.13, abs(f))) * patches;
    float halo = (1.0 - smoothstep(0.05, 0.55, abs(f))) * patches;
    float pulse = 0.78 + 0.22 * sin(fx_time.x * 1.5 + seed * 3.0 + p.y * 2.4);
    surf += glow.rgb * halo * 0.16 * rock.w;
    surf = mix(surf, glow.rgb * 1.25 + vec3(0.12), vein * rock.w * pulse);

    // --- Контур и цветной край --------------------------------------------
    float outline = smoothstep(0.76, 0.90, edge);
    float rim = smoothstep(0.42, 0.74, edge) * (1.0 - outline);
    surf += glow.rgb * rim * (0.20 + 0.42 * mid_mask);
    surf = mix(surf, vec3(0.030, 0.030, 0.085), outline * 0.80);

    // --- Кристаллы ---------------------------------------------------------
    vec3 gem = glow.rgb * (0.80 + 0.75 * high_mask + 0.35 * mid_mask) + vec3(0.30) * high_mask;
    gem += glow.rgb * smoothstep(0.35, 0.85, edge) * 0.65;
    vec3 lit = mix(surf, gem * (0.86 + 0.14 * pulse), emissive);

    // --- Дымка вдали -------------------------------------------------------
    float depth = clamp((-var_position.z - 170.0) / 900.0, 0.0, 1.0);
    lit = mix(lit, vec3(0.085, 0.055, 0.200) + rock.rgb * 0.06, depth * depth * 0.40);

    lit = lit * 1.10;
    lit = lit - lit * lit * 0.10;
    out_fragColor = vec4(clamp(lit, 0.0, 1.0), 1.0);
}
