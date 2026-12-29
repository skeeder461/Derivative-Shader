layout(location = 0) out vec3 sceneColor;
layout(location = 1) out vec4 historyOut;
layout(location = 2) out vec2 depthOut;

/* RENDERTARGETS: 3,13,14 */

/*
    const int colortex13Format = RGBA16F;
    const int colortex14Format = RG16F;
    const bool colortex13Clear = false;
    const bool colortex14Clear = false;
*/

#include "/lib/Head/Common.inc"
#include "/lib/Head/Uniforms.inc"
#include "/lib/Head/Functions.inc"

uniform sampler2D colortex13;
uniform sampler2D colortex14;

ivec2 tsrClampR(ivec2 t) {
    return clamp(t, ivec2(0), ivec2(renderSize) - 1);
}

vec3 tsrFetch(ivec2 t) {
    return texelFetch(colortex3, tsrClampR(t), 0).rgb;
}

vec3 tsrToYCoCg(vec3 c) {
    return vec3(dot(c, vec3(0.25, 0.5, 0.25)), dot(c, vec3(0.5, 0.0, -0.5)), dot(c, vec3(-0.25, 0.5, -0.25)));
}

vec3 tsrFromYCoCg(vec3 y) {
    return vec3(y.x + y.y - y.z, y.x + y.z, y.x - y.y - y.z);
}

float tsrKernel(float x2) {
    x2 = min(x2, 4.0);
    float a = 0.4 * x2 - 1.0;
    float b = 0.25 * x2 - 1.0;
    return (1.5625 * a * a - 0.5625) * b * b;
}

const ivec2 tsrCorners[4] = ivec2[4](ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1), ivec2(1, 1));

vec4 tsrClosest(ivec2 t) {
    float d0 = texelFetch(depthtex0, tsrClampR(t), 0).x;
    vec4 best = vec4(vec2(t), d0, 0.0);

    #if defined DISTANT_HORIZONS
        if (d0 >= 1.0) {
            best = vec4(vec2(t), texelFetch(dhDepthTex0, tsrClampR(t), 0).x, 1.0);
            for (int i = 0; i < 4; ++i) {
                ivec2 st = t + tsrCorners[i];
                float sd = texelFetch(dhDepthTex0, tsrClampR(st), 0).x;
                best = sd < best.z ? vec4(vec2(st), sd, 1.0) : best;
            }
            return best;
        }
    #endif

    for (int i = 0; i < 4; ++i) {
        ivec2 st = t + tsrCorners[i];
        float sd = texelFetch(depthtex0, tsrClampR(st), 0).x;
        best = sd < best.z ? vec4(vec2(st), sd, 0.0) : best;
    }

    return best;
}

vec4 tsrReproject(vec3 sp, bool dh) {
    vec3 vp;

    #if defined DISTANT_HORIZONS
        if (dh) {
            vp = ScreenToViewSpaceRawDH(sp);
        } else {
            vp = ScreenToViewSpaceRaw(sp);
        }
    #else
        vp = ScreenToViewSpaceRaw(sp);
    #endif

    float curlin = -vp.z;
    vec3 pos = transMAD(gbufferModelViewInverse, vp);

    #if defined DISTANT_HORIZONS
        if (dh) {
            pos += cameraPosition - previousCameraPosition;
            pos = transMAD(gbufferPreviousModelView, pos);
            vec3 dhndc = projMAD(dhPreviousProjection, pos) / -pos.z;
            return vec4(dhndc.xy * 0.5 + 0.5, -pos.z, curlin);
        }
    #endif

    if (sp.z > 0.56) pos += cameraPosition - previousCameraPosition;
    pos = transMAD(gbufferPreviousModelView, pos);
    vec3 ndc = projMAD(gbufferPreviousProjection, pos) / -pos.z;

    return vec4(ndc.xy * 0.5 + 0.5, -pos.z, curlin);
}

vec2 tsrPrevDepthRange(vec2 uv) {
    ivec2 i0 = ivec2(floor(uv * nativeSize - 0.5));
    vec4 quad = textureGather(colortex14, vec2(i0 + 1) * nativePixelSize, 0);
    return vec2(minOf(quad), maxOf(quad));
}

vec4 tsrHistory(vec2 uv) {
    vec2 pos = uv * nativeSize;
    vec2 cp = floor(pos - 0.5) + 0.5;
    vec2 f = pos - cp;
    vec2 f2 = f * f;
    vec2 f3 = f2 * f;

    const float s = float(TSR_SHARPNESS);

    vec2 w0 = -s * f3 + 2.0 * s * f2 - s * f;
    vec2 w1 = (2.0 - s) * f3 - (3.0 - s) * f2 + 1.0;
    vec2 w2 = (s - 2.0) * f3 + (3.0 - 2.0 * s) * f2 + s * f;
    vec2 w3 = s * f3 - s * f2;
    vec2 w12 = w1 + w2;

    vec2 lo = 0.5 * nativePixelSize;
    vec2 hi = 1.0 - lo;
    vec2 tc0 = clamp((cp - 1.0) * nativePixelSize, lo, hi);
    vec2 tc3 = clamp((cp + 2.0) * nativePixelSize, lo, hi);
    vec2 tc12 = clamp((cp + w2 / w12) * nativePixelSize, lo, hi);

    float l0 = w12.x * w0.y;
    float l1 = w0.x * w12.y;
    float l2 = w12.x * w12.y;
    float l3 = w3.x * w12.y;
    float l4 = w12.x * w3.y;

    vec4 col = texture(colortex13, vec2(tc12.x, tc0.y)) * l0
             + texture(colortex13, vec2(tc0.x, tc12.y)) * l1
             + texture(colortex13, vec2(tc12.x, tc12.y)) * l2
             + texture(colortex13, vec2(tc3.x, tc12.y)) * l3
             + texture(colortex13, vec2(tc12.x, tc3.y)) * l4;

    return col / (l0 + l1 + l2 + l3 + l4);
}

void main() {
    vec2 jit = taaOffset * renderSize * 0.5;
    vec2 pn = gl_FragCoord.xy * renderRatio;
    vec2 q = pn + jit - 0.5;

    ivec2 c0 = ivec2(floor(q));
    ivec2 sel = ivec2(step(0.5, fract(q)));

    vec3 acc = vec3(0.0);
    float wsum = 0.0;
    float dmin2 = 16.0;
    vec3 m1 = vec3(0.0);
    vec3 m2 = vec3(0.0);
    vec3 rgbmin = vec3(1e5);
    vec3 rgbmax = vec3(-1e5);

    ivec2 nt = c0 + sel;

    for (int j = -1; j <= 1; ++j) {
        for (int i = -1; i <= 1; ++i) {
            ivec2 t = nt + ivec2(i, j);
            vec2 d = vec2(t) + 0.5 - jit - pn;
            float dist2 = dot(d, d);

            vec3 c = tsrFetch(t);
            float w = tsrKernel(dist2);
            dmin2 = min(dmin2, dist2);
            acc += c * w;
            wsum += w;

            vec3 yc = tsrToYCoCg(c);
            m1 += yc;
            m2 += yc * yc;
            rgbmin = min(rgbmin, c);
            rgbmax = max(rgbmax, c);
        }
    }

    vec3 cur = wsum > 1e-3 ? acc / wsum : tsrFetch(nt);
    cur = clamp(cur, rgbmin, rgbmax);

    vec4 cl = tsrClosest(nt);
    vec2 cuv = (cl.xy + 0.5 - jit) * renderPixel;
    vec4 rp = tsrReproject(vec3(cuv, cl.z), cl.w > 0.5);

    vec2 motion = rp.xy - cuv;
    vec2 puv = gl_FragCoord.xy * nativePixelSize + motion;
    float speed = length(motion * nativeSize);

    bool inside = all(greaterThan(puv, vec2(0.0))) && all(lessThan(puv, vec2(1.0)));

    vec2 range = tsrPrevDepthRange(puv);
    float expd = rp.z;
    float tol = 0.02 + 0.003 * min(speed, 8.0);
    float mism = max(range.x * (1.0 - tol) - expd, expd - range.y * (1.0 + tol)) / max(expd, 0.05);
    float depthclip = saturate(1.0 - max(mism, 0.0) * 8.0 * float(TSR_REJECTION));
    if (!inside || expd <= 0.0) depthclip = 0.0;

    float preve = texture(colortex14, clamp(puv, 0.5 * nativePixelSize, 1.0 - 0.5 * nativePixelSize)).g * depthclip;

    vec4 hist = tsrHistory(clamp(puv, vec2(0.0), vec2(1.0)));
    vec3 hrgb = hist.rgb;
    float age = hist.a;

    if (any(isnan(hist)) || any(isinf(hist))) {
        hrgb = cur;
        age = 0.0;
    }

    vec3 mean = m1 / 9.0;
    vec3 sigma = sqrt(max(m2 / 9.0 - mean * mean, 0.0));

    vec3 hy = tsrToYCoCg(hrgb);
    float agree = 1.0 - saturate(length(hy - mean) / (length(sigma) * 3.0 + 0.03));
    if (inside) depthclip = max(depthclip, agree * 0.85);

    float stillness = 1.0 - saturate(speed);
    float frameLimit = float(TSR_HISTORY_FRAMES) * (1.0 + stillness);

    age = min(age, frameLimit) * depthclip;


    vec3 lo = mean - sigma * 1.25;
    vec3 hi = mean + sigma * 1.25;

    vec3 ctr = 0.5 * (lo + hi);
    vec3 ext = 0.5 * (hi - lo) + 1e-4;
    vec3 v = hy - ctr;
    vec3 vu = abs(v) / ext;
    float mu = max(vu.x, max(vu.y, vu.z));
    vec3 hc = mu > 1.0 ? ctr + v / mu : hy;

    float clipdist = length(hy - hc);
    hrgb = tsrFromYCoCg(hc);

    float curY = tsrToYCoCg(cur).x;
    float ev = mix(preve, curY - hy.x, 0.1);
    float change = saturate((abs(ev) - 1.0 * sigma.x - 0.01) * 10.0);
    if (depthclip < 0.5) ev = 0.0;

    float reactive = change * 0.75 + saturate(speed * 0.08) * 0.25 + saturate(clipdist * 4.0) * saturate(speed * 0.5) * 0.15;
    float newage = min(age + 1.0, frameLimit);
    newage = max(1.0, newage * (1.0 - reactive));

    float quality = 1.0 - saturate(dmin2 * 1.5);
    float alpha = (1.0 / newage) * mix(0.6, 1.0, quality);
    alpha = newage <= 1.0 ? 1.0 : alpha;
    vec3 result = mix(hrgb, cur, alpha);

    if (any(isnan(result)) || any(isinf(result))) {
        result = cur;
        newage = 1.0;
    }

    result = clamp(result, 0.0, 1.0);

    sceneColor = result;
    historyOut = vec4(result, newage);
    depthOut = vec2(rp.w, ev);
}
