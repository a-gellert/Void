#version 140

in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 tint2;    // rgb — второй цвет облаков, w — его сила
    mediump vec4 shape;    // x — повторы по кругу (целое), y — растяжение по высоте, z — сдвиг, w — контраст
};

void main()
{
    vec2 uv = vec2(var_texcoord0.x * shape.x + shape.z, (var_texcoord0.y - 0.5) * shape.y + 0.5);
    vec4 base = texture(tex0, uv);
    float density = clamp((base.a - 0.5) * shape.w + 0.5, 0.0, 1.0);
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

    // Second cloud bank: the same mask turned over and shifted, so the two colours never overlap exactly.
    float bank = texture(tex0, vec2(shape.z * 1.7 + 0.37 - var_texcoord0.x * shape.x, 1.0 - uv.y)).a;
    float mask = smoothstep(0.30, 0.78, bank) * tint2.w;
    col = mix(col, tint2.rgb * (0.55 + 0.75 * bank), mask);
    density = max(density, bank * mask);

    // The texture is pinched to a point at the poles: clouds melt away before they get there.
    float pole = min(var_texcoord0.y, 1.0 - var_texcoord0.y);
    density *= smoothstep(0.02, 0.24, pole);

    float alpha = clamp((density * 0.92 + 0.06) * tint.w * 1.55, 0.0, 0.94);
    out_fragColor = vec4(col, alpha);
}
