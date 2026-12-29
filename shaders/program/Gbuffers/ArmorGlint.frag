#include "/lib/Head/RenderScale.glsl"

out vec3 albedoData;

/* DRAWBUFFERS:6 */

uniform sampler2D tex;

in vec2 texcoord;

void main() {
	if (outsideRender(gl_FragCoord.xy)) discard;

	albedoData = texture(tex, texcoord, textureBias).rgb;
}
