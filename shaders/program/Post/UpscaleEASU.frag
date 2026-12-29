layout(location = 0) out vec3 sceneColor;

/* DRAWBUFFERS:3 */

uniform sampler2D colortex3;
uniform float viewWidth;
uniform float viewHeight;

#include "/lib/Head/RenderScale.glsl"

vec3 fetchinput(ivec2 pos) {
    return texelFetch(colortex3, clamp(pos, ivec2(0), ivec2(renderSize) - 1), 0).rgb;
}

float easuLuma(vec3 col) {
    return col.g + 0.5 * (col.r + col.b);
}

void easuSet(inout vec2 dir, inout float len, float weight, float top, float leftval, float centre, float rightval, float bottom) {
    float dc = rightval - centre;
    float cb = centre - leftval;
    float dirx = rightval - leftval;
    float lenx = clamp(abs(dirx) / max(max(abs(dc), abs(cb)), 1e-5), 0.0, 1.0);

    float ec = bottom - centre;
    float ca = centre - top;
    float diry = bottom - top;
    float leny = clamp(abs(diry) / max(max(abs(ec), abs(ca)), 1e-5), 0.0, 1.0);

    dir += vec2(dirx, diry) * weight;
    len += (lenx * lenx + leny * leny) * weight;
}

void easuTap(inout vec3 colorsum, inout float weightSum, vec2 offset, vec2 dir, vec2 len2, float lobe, float clippoint, vec3 col) {
    vec2 rotated = vec2(dot(offset, dir), dot(offset, vec2(-dir.y, dir.x))) * len2;
    float d2 = min(dot(rotated, rotated), clippoint);
    float wbase = 0.4 * d2 - 1.0;
    float wwindow = lobe * d2 - 1.0;
    wbase = 1.5625 * wbase * wbase - 0.5625;
    float weight = wbase * wwindow * wwindow;
    colorsum += col * weight;
    weightSum += weight;
}

vec3 upscaleEASU() {
    vec2 srcpos = gl_FragCoord.xy * renderRatio - 0.5;
    vec2 basepos = floor(srcpos);
    vec2 pp = srcpos - basepos;
    ivec2 ip = ivec2(basepos);

    vec3 b = fetchinput(ip + ivec2( 0, -1));
    vec3 c = fetchinput(ip + ivec2( 1, -1));
    vec3 e = fetchinput(ip + ivec2(-1,  0));
    vec3 f = fetchinput(ip);
    vec3 g = fetchinput(ip + ivec2( 1,  0));
    vec3 h = fetchinput(ip + ivec2( 2,  0));
    vec3 i = fetchinput(ip + ivec2(-1,  1));
    vec3 j = fetchinput(ip + ivec2( 0,  1));
    vec3 k = fetchinput(ip + ivec2( 1,  1));
    vec3 l = fetchinput(ip + ivec2( 2,  1));
    vec3 n = fetchinput(ip + ivec2( 0,  2));
    vec3 o = fetchinput(ip + ivec2( 1,  2));

    float bL = easuLuma(b), cL = easuLuma(c), eL = easuLuma(e), fL = easuLuma(f);
    float gL = easuLuma(g), hL = easuLuma(h), iL = easuLuma(i), jL = easuLuma(j);
    float kL = easuLuma(k), lL = easuLuma(l), nL = easuLuma(n), oL = easuLuma(o);

    vec2 dir = vec2(0.0);
    float len = 0.0;
    easuSet(dir, len, (1.0 - pp.x) * (1.0 - pp.y), bL, eL, fL, gL, jL);
    easuSet(dir, len, pp.x * (1.0 - pp.y),         cL, fL, gL, hL, kL);
    easuSet(dir, len, (1.0 - pp.x) * pp.y,         fL, iL, jL, kL, nL);
    easuSet(dir, len, pp.x * pp.y,                 gL, jL, kL, lL, oL);

    float dirlength = dot(dir, dir);
    if (dirlength < 1.0 / 32768.0) {
        dir = vec2(1.0, 0.0);
    } else {
        dir *= inversesqrt(dirlength);
    }

    len *= 0.5;
    len *= len;
    float stretch = dot(dir, dir) / max(abs(dir.x), abs(dir.y));
    vec2 len2 = vec2(1.0 + (stretch - 1.0) * len, 1.0 - 0.5 * len);
    float lobe = 0.5 - 0.29 * len;
    float clippoint = 1.0 / lobe;

    vec3 colorsum = vec3(0.0);
    float weightSum = 0.0;
    easuTap(colorsum, weightSum, vec2( 0.0, -1.0) - pp, dir, len2, lobe, clippoint, b);
    easuTap(colorsum, weightSum, vec2( 1.0, -1.0) - pp, dir, len2, lobe, clippoint, c);
    easuTap(colorsum, weightSum, vec2(-1.0,  1.0) - pp, dir, len2, lobe, clippoint, i);
    easuTap(colorsum, weightSum, vec2( 0.0,  1.0) - pp, dir, len2, lobe, clippoint, j);
    easuTap(colorsum, weightSum, vec2( 0.0,  0.0) - pp, dir, len2, lobe, clippoint, f);
    easuTap(colorsum, weightSum, vec2(-1.0,  0.0) - pp, dir, len2, lobe, clippoint, e);
    easuTap(colorsum, weightSum, vec2( 1.0,  1.0) - pp, dir, len2, lobe, clippoint, k);
    easuTap(colorsum, weightSum, vec2( 2.0,  1.0) - pp, dir, len2, lobe, clippoint, l);
    easuTap(colorsum, weightSum, vec2( 2.0,  0.0) - pp, dir, len2, lobe, clippoint, h);
    easuTap(colorsum, weightSum, vec2( 1.0,  0.0) - pp, dir, len2, lobe, clippoint, g);
    easuTap(colorsum, weightSum, vec2( 1.0,  2.0) - pp, dir, len2, lobe, clippoint, o);
    easuTap(colorsum, weightSum, vec2( 0.0,  2.0) - pp, dir, len2, lobe, clippoint, n);

    vec3 minimum = min(min(f, g), min(j, k));
    vec3 maximum = max(max(f, g), max(j, k));
    return clamp(colorsum / weightSum, minimum, maximum);
}

void main() {
    ivec2 texel = ivec2(gl_FragCoord.xy);

    #ifndef RENDER_SCALED
        sceneColor = texelFetch(colortex3, texel, 0).rgb;
    #elif UPSCALE_VIEW == 1
        sceneColor = outsideRender(gl_FragCoord.xy) ? vec3(0.0) : texelFetch(colortex3, texel, 0).rgb;
    #elif UPSCALE_METHOD == 0
        sceneColor = texture(colortex3, toBufferUV(gl_FragCoord.xy * nativePixelSize)).rgb;
    #else
        sceneColor = upscaleEASU();
    #endif
}
