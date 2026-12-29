layout(location = 0) out vec3 sceneColor;

/* DRAWBUFFERS:3 */

uniform sampler2D nisOutSampler;

#include "/lib/Head/RenderScale.glsl"

void main() {
    sceneColor = texelFetch(nisOutSampler, ivec2(gl_FragCoord.xy), 0).rgb;
}
