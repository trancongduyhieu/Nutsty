#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float bend;
    float mirror;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    // The ink occupies the middle half of the texture. Keep the spare lower
    // quarter for the last row's fading reflection.
    vec2 p = qt_TexCoord0 * vec2(2., 2.) - vec2(1., .5);
    float alpha = 1.;
    if (p.y > 1.04) {
        float gap = p.y - 1.04;
        alpha = mirror * .24 * (1. - smoothstep(0., .44, gap));
        p.y = 1. - gap * 1.4;
    }
    float x = p.x - .035 * bend * (.5 - p.y);
    float edge = x*x;
    float arc = bend * .11 * (edge - .5);
    float y = .5 + (p.y - .5 - arc + .022*x) / (.88 - .09*edge);
    vec2 uv = vec2(.5 + .5*x*(1. + .18*edge), .25 + .5*y);
    fragColor = texture(source, uv) * (qt_Opacity * alpha);
}
