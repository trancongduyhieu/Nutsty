#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float excursion;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 size = vec2(380., 190.);
    vec2 p = qt_TexCoord0 * size;
    vec2 d = p - vec2(p.x < 152. ? 89. : 215., 103.);
    float r = length(d);
    // Flex the cone inside its fixed surround. Preserve the original cloth texture.
    float flex = excursion * (1. - smoothstep(23., 44., r));
    vec2 offset = (0.16 * d + vec2(0., 2.3)) * flex;
    vec4 texel = texture(source, (p - offset) / size);
    float slope = smoothstep(8., 28., r) * d.y / max(r, 1.);
    texel.rgb *= 1. + flex * (0.23 * slope - 0.04);
    fragColor = texel * qt_Opacity;
}
