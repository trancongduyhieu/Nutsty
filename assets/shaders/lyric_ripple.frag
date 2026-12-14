#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float seconds;
    vec2 reveal;
    float splitY;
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
    // A thin moving meniscus folds the image just above the falling front.
    // Work in logical pixels so the speed stays constant across screen scales.
    float t = seconds;
    float y = p.y + 4.*sin(p.x*.013 + t*3.) + 1.4*sin(p.x*.028 - t*2.);
    float front = mod(p.y + .18*(y-p.y) - 49.1*t + 117. + 103., 206.) - 103.;
    float lip = exp(-abs(front)*.85);
    float fold = smoothstep(-21.,-1.,front)*(1.-smoothstep(-.65,.2,front));
    vec2 offset = vec2(0., y-p.y);
    offset.x += 16.*fold - 54.*lip + 2.*sin(y*.052-t*2.);
    offset.y += 4.*fold - 2.*lip;

    // Uneven rivulets slide down separate lanes. Their tapered tails refract
    // a sliver of the glyph below, including where the backdrop is transparent.
    float lane = floor(p.x/54.);
    float seed = hash(vec2(lane,3.));
    float travel = p.y - t*(78.+seed*66.) + seed*407.;
    float along = mod(travel, 327.) - 230.;
    float center = 11.+seed*32. + 1.9*sin(p.y*.056 + seed*42. + t);
    float dx = mod(p.x,54.) - center;
    float tail = smoothstep(-122.,-8.,along)*(1.-smoothstep(0.,14.,along));
    float width = .55 + 1.7*tail*tail;
    float ridge = exp(-abs(dx)/width)*tail;
    offset.y += 8.*ridge;
    offset.x += 5.*ridge*sign(dx);
    vec2 uv = (p + offset)/size;
    vec4 ink = texture(source,uv);
    float endX = uv.y*size.y < splitY ? reveal.x : reveal.y;
    ink *= 1.-smoothstep(endX-48., endX+35., uv.x*size.x);
    float grain = hash(floor(p));
    // Worn letterpress: small clustered bites out of the ink, fixed to the page.
    float wear = hash(floor(p/vec2(4.,3.))) * .6 + hash(floor(p/2.)) * .4;
    ink *= 1. - .85*smoothstep(.80,.93,wear) - .45*smoothstep(.88,1.,grain);
    // Thin vertical refraction inside the trail. Stretch existing ink along
    // the path of the drop, rather than painting spikes on every letter.
    float film = smoothstep(-190., -60., along)*(1.-smoothstep(-6., 8., along));
    float strand = (1.-smoothstep(.4, 1.9, abs(dx))) * film;
    float streak = texture(source, (p+vec2(-2., -26.))/size).a;
    float glint = texture(source, (p+vec2(2., 23.))/size).a;
    ink = mix(ink, texture(source,uv+vec2(.009, .023)), strand*.86);
    glint = max(streak,glint)*strand;
    vec2 cell = floor(p/vec2(3.,2.));
    float dust = hash(cell);
    vec2 trail = vec2((hash(cell.yx)-.5)*120., 10.+dust*46.);
    float fleck = texture(source,uv-trail/size).a * smoothstep(.84,1.,dust)
                * (.54+.22*sin(t*4.+dust*500.))*grain;
    vec4 drop = tint*min(1.,fleck+glint*.87)*(1.-smoothstep(endX,endX+38.,p.x));
    fragColor = (ink + drop*(1.-ink.a))*qt_Opacity;
}
