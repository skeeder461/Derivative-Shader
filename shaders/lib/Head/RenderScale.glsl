#ifndef INCLUDE_RENDER_SCALE
#define INCLUDE_RENDER_SCALE

#include "/Settings.glsl"

#if defined UPSCALING && !defined VOXY
    #define RENDER_SCALED
#endif

#if defined RENDER_SCALED && UPSCALE_METHOD == 4
    #define UPSCALE_TEMPORAL
#endif

#if defined TAA_ENABLED || defined UPSCALE_TEMPORAL
    #define JITTER_ENABLED
#endif

uniform vec2 nativeSize;
uniform vec2 nativePixelSize;
uniform vec2 taaOffset;

#ifdef RENDER_SCALED
    #define renderSize (floor(nativeSize * (0.5 * RENDER_SCALE)) * 2.0)
    #define renderPixel (1.0 / renderSize)
    #define renderRatio (renderSize * nativePixelSize)
#else
    #define renderSize nativeSize
    #define renderPixel nativePixelSize
    #define renderRatio vec2(1.0)
#endif

#define screenSize renderSize
#define screenPixelSize renderPixel
#define taaOffset (taaOffset / renderRatio)

#if defined RENDER_SCALED && defined UPSCALE_MIP_BIAS
    const float textureBias = log2(float(RENDER_SCALE));
    const float gradientScale = float(RENDER_SCALE);
#else
    const float textureBias = 0.0;
    const float gradientScale = 1.0;
#endif

vec4 scaleClip(vec4 clippos) {
    #ifdef RENDER_SCALED
        clippos.xy = clippos.xy * renderRatio + (renderRatio - 1.0) * clippos.w;
    #endif
    return clippos;
}

bool outsideRender(vec2 fragpos) {
    #ifdef RENDER_SCALED
        return any(greaterThanEqual(fragpos, renderSize));
    #else
        return false;
    #endif
}

vec2 toBufferUV(vec2 uv) {
    #ifdef RENDER_SCALED
        return clamp(uv, 0.5 * renderPixel, 1.0 - 0.5 * renderPixel) * renderRatio;
    #else
        return clamp(uv, 0.5 * nativePixelSize, 1.0 - 0.5 * nativePixelSize);
    #endif
}

vec2 toMipUV(vec2 uv, int lod) {
    #ifdef RENDER_SCALED
        float mipsize = exp2(float(lod));
        vec2 lowerbound = 0.5 * mipsize * nativePixelSize;
        vec2 upperbound = (max(floor(renderSize / mipsize), vec2(1.0)) - 0.5) * mipsize * nativePixelSize;
        return clamp(uv * renderRatio, lowerbound, max(lowerbound, upperbound));
    #else
        return uv;
    #endif
}

#endif
