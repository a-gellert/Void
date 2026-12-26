#version 140

in highp vec4 var_position;
in mediump vec3 var_normal;
in mediump vec2 var_texcoord0;
in mediump vec3 var_local;
in mediump float var_t;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 fx;       // x: 1 rainbow, 2 flame, 3 pulse; yzw: second colour
    highp vec4 fx_time;
};

void main()
{
    vec4 base = texture(tex0, var_texcoord0);

    // t = 0 at the nozzle, t = 1 at the far tip (pre-stretch parameter, so the
    // whole 2.5x boost plume stays visible).
    float t = var_t;
    float radial = clamp(length(var_local.xy) / 0.34, 0.0, 1.0);

    // Premium trails: the colour runs along the plume.
    vec3 paint = tint.rgb;
    float time = fx_time.x;
    if (fx.x > 2.5) {
        float ring_wave = smoothstep(0.25, 0.75, 0.5 + 0.5 * sin(t * 22.0 - time * 16.0));
        paint = mix(tint.rgb * 0.75, fx.yzw * 1.35, ring_wave);
    } else if (fx.x > 1.5) {
        float lick = 0.5 + 0.5 * sin(t * 13.0 - time * 21.0 + sin(var_local.x * 14.0 + time * 9.0) * 1.6);
        paint = mix(fx.yzw, tint.rgb, clamp(t * 1.25 + (lick - 0.5) * 0.55, 0.0, 1.0));
    } else if (fx.x > 0.5) {
        paint = 0.55 + 0.45 * cos(6.2831 * (t * 1.15 - time * 0.9 + vec3(0.0, 0.33, 0.67)));
    }
    vec3 tail_colour = base.rgb * paint * 2.05 + paint * 0.30;
    vec3 hot_core = vec3(1.62, 1.52, 1.40);
    vec3 colour = mix(hot_core, tail_colour, smoothstep(0.01, 0.38, t));

    // Bright white nozzle base, soft coloured plume, fading tip.
    float body = (1.0 - radial * radial) * (1.0 - t * 0.24);
    float tip_fade = 1.0 - smoothstep(0.82, 1.0, t);
    float alpha = body * tip_fade * clamp(base.a * tint.w * 1.15, 0.0, 1.0);
    // White-hot centre line keeps the plume readable even at high boost.
    colour += hot_core * pow(1.0 - radial, 3.0) * (1.0 - t * 0.45) * 0.52;

    // Extra Fresnel-like rim on the plume gives it volume in space.
    vec3 view_dir = normalize(-var_position.xyz);
    float rim = pow(1.0 - max(dot(normalize(var_normal), view_dir), 0.0), 2.0);
    colour += tail_colour * rim * (0.62 + 0.40 * t);
    colour = colour / (colour + vec3(0.88)) * 1.34;

    out_fragColor = vec4(colour, clamp(alpha, 0.0, 1.0));
}
