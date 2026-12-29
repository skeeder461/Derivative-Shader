layout(location = 0) out vec3 sceneColor;

/* DRAWBUFFERS:3 */

uniform sampler2D colortex3;

#include "/lib/Head/RenderScale.glsl"

const float lzPi = 3.14159265358979;

float lanczos3(float x) {
    x = abs(x);
    if (x < 1e-5) return 1.0;
    if (x >= 3.0) return 0.0;
    float px = lzPi * x;
    return 3.0 * sin(px) * sin(px * (1.0 / 3.0)) / (px * px);
}

vec3 fetchlz(ivec2 pos) {
    return texelFetch(colortex3, clamp(pos, ivec2(0), ivec2(renderSize) - 1), 0).rgb;
}

vec3 upscaleLanczos() {
    vec2 srcpos = gl_FragCoord.xy * renderRatio - 0.5;
    vec2 flr = floor(srcpos);
    vec2 fr = srcpos - flr;
    ivec2 base = ivec2(flr);

    float wx[6];
    float wy[6];
    float sumx = 0.0;
    float sumy = 0.0;

    for (int i = 0; i < 6; ++i) {
        float o = float(i - 2);
        wx[i] = lanczos3(o - fr.x);
        wy[i] = lanczos3(o - fr.y);
        sumx += wx[i];
        sumy += wy[i];
    }

    float norm = 1.0 / (sumx * sumy);

    vec3 acc = vec3(0.0);
    vec3 mn = vec3(1e5);
    vec3 mx = vec3(-1e5);

    for (int y = 0; y < 6; ++y) {
        vec3 rowacc = vec3(0.0);
        for (int x = 0; x < 6; ++x) {
            vec3 c = fetchlz(base + ivec2(x - 2, y - 2));
            rowacc += c * wx[x];
            if (x >= 2 && x <= 3 && y >= 2 && y <= 3) {
                mn = min(mn, c);
                mx = max(mx, c);
            }
        }
        acc += rowacc * wy[y];
    }

    vec3 result = acc * norm;
    result = mix(result, clamp(result, mn, mx), float(LANCZOS_ANTIRING));

    return clamp(result, 0.0, 1.0);
}

void main() {
    sceneColor = upscaleLanczos();
}
