#version 140

// Станции, буровые, врата и обломки: цветная обшивка с панелями, акцентные полосы и живые окна.
// Клетки палитры ряда 9 задают роль поверхности: 5 и 6 — акцент, 3 — тёмные ниши, остальное — корпус.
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
    mediump vec4 hull;     // rgb — корпус, w — панелей на единицу длины модели
    mediump vec4 accent;   // rgb — полосы, w — доля светящихся окон
    mediump vec4 glow;     // rgb — огни, w — сдвиг рисунка
    highp vec4 fx_time;    // x — секунды, общие на весь проход
};

highp float hash(highp vec2 c)
{
    return fract(sin(dot(c, vec2(12.9898, 78.233))) * 4375.5453);
}

void main()
{
    vec4 base = texture(tex0, var_texcoord0);
    float lum = dot(base.rgb, vec3(0.30, 0.55, 0.15));
    float col = floor(var_texcoord0.x * 16.0);
    // Defold переворачивает V при импорте glTF: ряд палитры считается от верха.
    float row = floor((1.0 - var_texcoord0.y) * 16.0);
    float emissive = step(13.5, row);
    float is_accent = step(8.5, row) * step(row, 9.5) * step(4.5, col) * step(col, 6.5);
    float is_dark = step(8.5, row) * step(row, 9.5) * step(2.5, col) * step(col, 3.5);

    vec3 paint = hull.rgb * (0.40 + lum * 1.45);
    paint = mix(paint, accent.rgb * (col > 5.5 ? 0.62 : 1.0), is_accent);
    paint = mix(paint, hull.rgb * 0.20, is_dark);

    // --- Панели обшивки: сетка в плоскости грани --------------------------
    vec3 an = abs(var_local_normal);
    highp vec2 q = (an.y > an.x && an.y > an.z) ? var_local.xz : ((an.x > an.z) ? var_local.zy : var_local.xy);
    q = q * hull.w + vec2(glow.w, glow.w * 0.37);
    q.y += 0.5 * mod(floor(q.x), 2.0);
    highp vec2 cell = floor(q);
    vec2 d = abs(fract(q) - 0.5);
    float seam = smoothstep(0.455, 0.485, max(d.x, d.y));
    float r = hash(cell);
    float near = 1.0 - clamp((-var_position.z - 60.0) / 260.0, 0.0, 1.0);
    paint *= 0.90 + 0.20 * r;
    paint *= 1.0 - seam * 0.42 * (0.25 + 0.75 * near);

    // --- Свет --------------------------------------------------------------
    vec3 n = normalize(var_normal);
    vec3 l = normalize(var_light.xyz);
    vec3 v = normalize(-var_position.xyz);
    float ndl = dot(n, l);
    float edge = 1.0 - max(dot(n, v), 0.0);
    float mid_mask = smoothstep(-0.06, 0.10, ndl);
    float high_mask = smoothstep(0.45, 0.60, ndl);
    vec3 shadow = paint * vec3(0.44, 0.44, 0.76) + vec3(0.020, 0.020, 0.055);
    vec3 high = mix(paint, vec3(1.0, 0.98, 0.94), 0.24) * 1.14;
    vec3 surf = mix(shadow, paint, mid_mask);
    surf = mix(surf, high, high_mask * 0.78);

    // --- Окна: часть панелей горит, часть иногда гаснет -------------------
    float side = 1.0 - smoothstep(0.55, 0.80, an.y);
    float lamp = step(1.0 - accent.w, hash(cell + vec2(7.3, 1.9))) * side * (1.0 - is_accent) * (1.0 - emissive);
    float pane = (1.0 - smoothstep(0.20, 0.25, d.x)) * (1.0 - smoothstep(0.10, 0.15, d.y));
    float blink = step(0.12, fract(r * 7.0 + fx_time.x * 0.06));
    vec3 window_light = mix(vec3(1.0, 0.86, 0.52), glow.rgb, step(0.62, r));
    surf = mix(surf, window_light * 1.15, lamp * pane * blink);

    // --- Контур и край -----------------------------------------------------
    float outline = smoothstep(0.80, 0.93, edge);
    float rim = smoothstep(0.50, 0.80, edge) * (1.0 - outline);
    surf += mix(glow.rgb, accent.rgb, 0.35) * rim * (0.16 + 0.30 * mid_mask);
    surf = mix(surf, vec3(0.025, 0.032, 0.085), outline * 0.78);

    // --- Огни: золотые клетки берут акцент, остальные — цвет темы ---------
    float pulse = 0.88 + 0.12 * sin(fx_time.x * 2.2 + glow.w + var_local.y * 0.4);
    float warm = step(2.5, col) * step(col, 3.5);
    float white = step(5.5, col) * step(col, 6.5);
    vec3 lamp_col = mix(glow.rgb, accent.rgb, warm);
    lamp_col = mix(lamp_col, vec3(1.0), white * 0.55);
    vec3 lit = mix(surf, lamp_col * 1.30 * pulse + vec3(0.06), emissive);

    float depth = clamp((-var_position.z - 190.0) / 900.0, 0.0, 1.0);
    lit = mix(lit, vec3(0.085, 0.055, 0.200) + hull.rgb * 0.05, depth * depth * 0.38);

    lit = lit * 1.08;
    lit = lit - lit * lit * 0.10;
    out_fragColor = vec4(clamp(lit, 0.0, 1.0), 1.0);
}
