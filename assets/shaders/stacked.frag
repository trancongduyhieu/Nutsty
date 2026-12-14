#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float bend;
    float curvature;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    // Bend both the baseline and cap height, keeping the center of each row fixed.
    vec2 p = qt_TexCoord0 * vec2(2., 2.) - vec2(1., .5);
    float x = p.x - .065 * bend * (.5 - p.y);
    float edge = x*x;
    float arc = bend * .38 * (edge - .25);
    float y = .5 + (p.y - .5 - arc + .048*x*curvature) / (.88 - .22*edge*curvature);
    vec2 uv = vec2(.5 + .5*x*(1. + .18*edge*curvature), .25 + .5*y);
    fragColor = texture(source, uv) * qt_Opacity;
}
