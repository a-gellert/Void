#version 140

// Плоский диск, нарисованный целиком в шейдере. Вид выбирает glow.w:
// 0 — воронка (диск чёрной дыры, глаз шторма, галактика), 1 — лавовое озеро, 2 — близкая звезда.
in highp vec4 var_position;
in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 tint;     // rgb — цвет у центра, w — непрозрачность
    mediump vec4 glow;     // rgb — цвет у края, w — вид
    highp vec4 shape;      // x — внутренний радиус, y — закрутка, z — скорость, w — число рукавов
    highp vec4 fx_time;    // x — секунды, общие на весь проход
};

highp float hash(highp vec2 p)
{
    p = fract(p * vec2(0.1031, 0.1137));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x * 7.13 + p.y * 3.7);
}

highp float noise(highp vec2 p)
{
    highp vec2 i = floor(p);
    highp vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main()
{
    highp vec2 p = var_texcoord0 * 2.0 - 1.0;
    highp float r = length(p);
    if (r > 0.999) discard;
    highp float time = fx_time.x;
    vec3 col;
    float alpha;

    if (glow.w < 0.5)
    {
        highp float t = clamp((r - shape.x) / (1.0 - shape.x), 0.0, 1.0);
        highp float a = atan(p.y, p.x) + shape.y * log(r + 0.04) - time * shape.z;
        highp vec2 q = vec2(cos(a), sin(a));
        float cloud = noise(q * (2.0 + r * 5.0) + 7.0) * 0.6 + noise(q * (5.0 + r * 13.0) + 19.0) * 0.4;
        float streak = noise(vec2(r * 46.0, 3.0 + q.x * 1.6 + q.y * 1.1));
        float arms = 0.5 + 0.5 * cos(a * floor(shape.w + 0.5));
        arms = mix(1.0, smoothstep(0.10, 0.95, arms * 0.62 + cloud * 0.5), step(0.5, shape.w));
        float body = smoothstep(0.0, 0.07, t) * pow(1.0 - t, 1.25);
        float dens = body * (0.34 + 0.95 * cloud) * (0.62 + 0.58 * streak) * arms;
        col = mix(tint.rgb * 1.25 + vec3(0.42) * (1.0 - smoothstep(0.0, 0.16, t)), glow.rgb, smoothstep(0.04, 0.62, t));
        col *= 0.72 + dens * 1.10;
        // Close to the camera the disc thins out: a ship can fly through it and still see the fight.
        float near = smoothstep(12.0, 120.0, length(var_position.xyz));
        alpha = clamp(dens * 2.3, 0.0, 1.0) * tint.w * step(shape.x, r) * (0.10 + 0.90 * near);
    }
    else if (glow.w < 1.5)
    {
        highp vec2 q = p * 7.0;
        float n1 = noise(q + vec2(time * 0.05, -time * 0.03));
        float n2 = noise(q * 2.3 - vec2(time * 0.08, time * 0.05) + n1 * 2.0);
        float crack = 1.0 - smoothstep(0.02, 0.24, abs(n1 * 0.6 + n2 * 0.4 - 0.5));
        float heat = 0.75 + 0.25 * sin(time * 0.8 + n1 * 9.0);
        float shore = smoothstep(1.0, 0.72, r + (n2 - 0.5) * 0.16);
        col = mix(glow.rgb * (0.22 + n2 * 0.34), tint.rgb * 1.2 + vec3(0.16) * crack, clamp(crack * 1.15 + 0.10 * n2, 0.0, 1.0) * heat);
        alpha = shore * tint.w;
    }
    else
    {
        highp float a = atan(p.y, p.x);
        float core = 1.0 - smoothstep(shape.x * 0.94, shape.x, r);
        float gran = noise(p * 26.0 + time * 0.10) * 0.5 + noise(p * 61.0 - time * 0.07) * 0.5;
        float limb = sqrt(max(0.0, 1.0 - (r / shape.x) * (r / shape.x)));
        highp float o = max(r - shape.x, 0.0) / (1.0 - shape.x);
        float rays = 0.72 + 0.28 * noise(vec2(cos(a), sin(a)) * 6.0 + time * 0.05) + 0.16 * noise(vec2(cos(a), sin(a)) * 17.0);
        float corona = pow(1.0 - o, 3.6) * rays;
        vec3 disc = mix(glow.rgb, tint.rgb, 0.35 + 0.65 * limb) * (0.86 + 0.36 * gran) + vec3(0.30) * limb;
        col = mix(mix(glow.rgb, tint.rgb, corona), disc, core);
        alpha = max(core, corona * 0.92) * tint.w;
    }
    out_fragColor = vec4(clamp(col, 0.0, 1.0), clamp(alpha, 0.0, 1.0));
}
