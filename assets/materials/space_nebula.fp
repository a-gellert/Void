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
    vec3 col = base.rgb * tint.rgb * 1.15;
    col += tint.rgb * base.a * 0.10;
    out_fragColor = vec4(col, clamp(base.a * tint.w * 1.10, 0.0, 1.0));
}
