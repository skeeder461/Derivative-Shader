#version 450 compatibility

#include "/lib/Head/RenderScale.glsl"


out vec3 albedoData;

/* DRAWBUFFERS:6 */

uniform sampler2D tex;

flat in vec3 tint;
in vec2 texcoord;

void main() {
	if (outsideRender(gl_FragCoord.xy)) discard;

	vec4 albedo = texture(tex, texcoord, textureBias);

	if (albedo.a < 0.1) discard;

	albedoData = albedo.rgb * tint;
}
