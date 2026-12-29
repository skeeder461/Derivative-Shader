layout(location = 0) out vec3 sceneColor;

/* DRAWBUFFERS:3 */

uniform sampler2D colortex3;
uniform float viewWidth;
uniform float viewHeight;

#include "/lib/Head/RenderScale.glsl"

vec3 fetchsharp(ivec2 pos) {
    return texelFetch(colortex3, clamp(pos, ivec2(0), ivec2(viewWidth, viewHeight) - 1), 0).rgb;
}

void main() {
    ivec2 texel = ivec2(gl_FragCoord.xy);
    vec3 e = texelFetch(colortex3, texel, 0).rgb;

    #if !defined RENDER_SCALED || UPSCALE_VIEW == 1 || UPSCALE_METHOD == 2
        sceneColor = e;
    #else
        vec3 b = fetchsharp(texel + ivec2( 0, -1));
        vec3 d = fetchsharp(texel + ivec2(-1,  0));
        vec3 f = fetchsharp(texel + ivec2( 1,  0));
        vec3 h = fetchsharp(texel + ivec2( 0,  1));

        vec3 ringMin = min(min(b, d), min(f, h));
        vec3 ringMax = max(max(b, d), max(f, h));

        vec3 hitmin = min(ringMin, e) / max(4.0 * ringMax, vec3(1e-5));
        vec3 hitmax = (1.0 - max(ringMax, e)) / min(4.0 * ringMin - 4.0, vec3(-1e-5));
        vec3 lobeColor = max(-hitmin, hitmax);

        float sharpness = exp2(-2.0 * (1.0 - RCAS_SHARPNESS));
        float lobe = max(-0.1875, min(max(lobeColor.r, max(lobeColor.g, lobeColor.b)), 0.0)) * sharpness;

        sceneColor = clamp((lobe * (b + d + f + h) + e) / (4.0 * lobe + 1.0), 0.0, 1.0);
    #endif
}
