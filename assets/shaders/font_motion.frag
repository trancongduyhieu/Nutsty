#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float trail;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    // A tapered vertical shutter keeps horizontal outlines and counters legible.
    vec4 sum = vec4(0.0);
    for (int i = -6; i <= 6; ++i) {
        float t = float(i) / 6.0;
        sum += texture(source, qt_TexCoord0 + vec2(0.0, t * trail)) * (7.0 - abs(float(i)));
    }
    fragColor = sum * (qt_Opacity / 49.0);
}
