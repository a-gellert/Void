#version 140

in highp vec4 var_position;
in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
};

void main()
{
    vec4 base = texture(tex0, var_texcoord0);

    // The ring atlas stores color and gaps in one RGBA texture. Tint supplies
    // the per-theme hue while the atlas keeps the physical ringlet pattern.
    vec3 color = base.rgb * tint.rgb * 1.08;
    color = color / (color + vec3(0.55)) * 1.22;
    float alpha = base.a * tint.w;

    // A faint forward-scattered glow on the sunward side sells the ice dust.
    float forward = smoothstep(0.35, 1.0, var_texcoord0.y);
    color += tint.rgb * forward * 0.06;
    out_fragColor = vec4(color, clamp(alpha, 0.0, 1.0));
}
