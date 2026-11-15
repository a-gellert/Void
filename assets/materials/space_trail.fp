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
};

void main()
{
    vec4 base = texture(tex0, var_texcoord0);

    // t = 0 at the nozzle, t = 1 at the far tip (pre-stretch parameter, so the
    // whole 2.5x boost plume stays visible).
    float t = var_t;
    float radial = clamp(length(var_local.xy) / 0.34, 0.0, 1.0);

    vec3 tail_colour = base.rgb * tint.rgb * 1.55 + tint.rgb * 0.18;
    vec3 hot_core = vec3(1.42, 1.36, 1.28);
    vec3 colour = mix(hot_core, tail_colour, smoothstep(0.01, 0.38, t));

    // Bright white nozzle base, soft coloured plume, fading tip.
    float body = (1.0 - radial * radial) * (1.0 - t * 0.24);
    float tip_fade = 1.0 - smoothstep(0.82, 1.0, t);
    float alpha = body * tip_fade * clamp(base.a * tint.w * 1.15, 0.0, 1.0);
    // White-hot centre line keeps the plume readable even at high boost.
    colour += hot_core * pow(1.0 - radial, 3.0) * (1.0 - t * 0.45) * 0.38;

    // Extra Fresnel-like rim on the plume gives it volume in space.
    vec3 view_dir = normalize(-var_position.xyz);
    float rim = pow(1.0 - max(dot(normalize(var_normal), view_dir), 0.0), 2.0);
    colour += tail_colour * rim * (0.52 + 0.40 * t);
    colour = colour / (colour + vec3(0.96)) * 1.28;

    out_fragColor = vec4(colour, clamp(alpha, 0.0, 1.0));
}
