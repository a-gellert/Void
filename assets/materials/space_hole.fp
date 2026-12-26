#version 140

// Горизонт событий: чёрный шар с тонким кольцом света по краю.
in highp vec4 var_position;
in mediump vec3 var_normal;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 tint;     // rgb — свет кольца
};

void main()
{
    float ndv = max(dot(normalize(var_normal), normalize(-var_position.xyz)), 0.0);
    float ring = smoothstep(0.52, 0.30, ndv);
    float hot = smoothstep(0.34, 0.16, ndv);
    vec3 col = tint.rgb * ring * 0.95 + vec3(1.0, 0.94, 0.84) * hot * 0.55;
    out_fragColor = vec4(clamp(col + vec3(0.004, 0.003, 0.010), 0.0, 1.0), 1.0);
}
