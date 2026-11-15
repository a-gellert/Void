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
    // The star dome palette cell is white stars on a dark navy background.
    // Luminance-as-alpha turns that backing into transparency so the painted
    // nebula behind the dome remains visible.
    float lum = max(base.r, max(base.g, base.b));
    float alpha = smoothstep(0.08, 0.62, lum) * tint.w;
    out_fragColor = vec4(base.rgb * tint.rgb * 1.05, alpha);
}
