#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float seconds;
    float age;
    vec2 origin;
    vec4 tint;
};
layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y)*q.z);
}

void main() {
    vec2 size = vec2(680.,260.);
    vec2 p = qt_TexCoord0 * size;
    vec2 d = p - origin;
    float r = length(d);
    float wave = r - age * 210.;
    float pulse = sin(wave * .19) * exp(-abs(wave)*.032) * exp(-age*1.9);
    // Long, narrow caustics stretch small sections of the letters.
    float u = p.x + 3.*sin(p.y*.069 + seconds*2.4);
    float phase = u*.057 - seconds*3. + .9*sin(.035*u + seconds);
    float seam = sin(phase);
    float ridge = exp(-abs(seam)*9.);
    float line = p.y + 2.*sin(p.x*.045 + seconds*3.);
    float across = sin(line*.083 + seconds*1.7);
    vec2 offset = 3.2*pulse*d/max(r,1.);
    offset.y += 2.3*sin(p.x*.022 - seconds*2.9) + 8.*ridge*sin(phase*13.)*(.6+.4*sin(p.x*.024+seconds*2.));
    offset.x += 6.*exp(-abs(across)*13.)*sin(across*15.)*smoothstep(.25,.95,sin(p.x*.018+seconds*3.));
    vec2 uv = (p + offset)/size;
    vec4 ink = texture(source, uv);
    float grain = hash(floor(p));
    ink *= 1. - .30*smoothstep(.93,1.,grain);
    // Break a few streaks into reflected droplets, sampled only near real ink.
    vec2 cell = floor(p/vec2(3.,2.));
    float seed = hash(cell);
    vec2 trail = vec2((seed-.5)*42., 14.+seed*28.);
    float fleck = texture(source, uv - trail/size).a * smoothstep(.90,.99,seed)
                * (.28+.22*sin(5.*seconds+seed*400.)) * grain;
    // A narrow refracted sliver can peek above or below a stroke.
    float glint = texture(source, uv + vec2(0., .068*sin(phase*7. + seconds))).a;
    float thread = exp(-abs(seam)*26.) * smoothstep(.15,.95,sin(u*.04-seconds*2.));
    vec4 drop = tint*min(1., fleck + glint*thread*.86);
    fragColor = (ink + drop*(1.-ink.a))*qt_Opacity;
}
