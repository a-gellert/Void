#version 140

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
    float density = base.a;
    float detail = max(base.r, max(base.g, base.b));

    // The palette texture is a neutral cloud mask: the sector tint decides the
    // dominant nebula color, while a warm accent is mixed into the dense cores.
    // This is what gives the purple arenas the orange ribbons seen in the
    // reference art without a second sky layer.
    vec3 cool = mix(tint.rgb, vec3(0.22, 0.38, 1.0), 0.30) * 0.52;
    vec3 theme = tint.rgb;
    vec3 warm = mix(tint.rgb, vec3(1.0, 0.43, 0.14), 0.62) * 1.30;

    vec3 col = mix(cool, theme, smoothstep(0.08, 0.62, density));
    col = mix(col, warm, smoothstep(0.56, 0.96, density) * 0.72);
    col *= 0.90 + detail * 0.35;

    float alpha = clamp((density * 0.92 + 0.06) * tint.w * 1.55, 0.0, 0.94);
    out_fragColor = vec4(col, alpha);
}
