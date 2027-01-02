#include "/lib/Lighting/PtCommon.glsl"

layout (rgba32f) uniform readonly image2D ptGeometryImage;
layout (rgba16f) uniform readonly image2D ptFilterImage;

uniform usampler3D ptVoxelSampler;

vec4 PtResolveLight(in vec3 normal, in vec3 viewPosition, in vec3 playerPosition) {
	vec3 gridHalf = vec3(textureSize(ptVoxelSampler, 0) / 2);
	vec3 edge = gridHalf - abs(playerPosition + fract(cameraPosition));
	float fade = saturate(min(edge.x, edge.z) / 16.0) * saturate(edge.y / 8.0);
	if (fade <= 0.0) return vec4(0.0);

	ivec2 traceSize = min(ivec2(ceil(renderSize / float(PT_RESOLUTION))), imageSize(ptFilterImage));
	ivec2 currentOffset = ivec2(0, (frameCounter & 1) * (imageSize(ptGeometryImage).y / 2));
	vec2 position = (gl_FragCoord.xy - 0.5 - vec2(PtJitter(frameCounter))) / float(PT_RESOLUTION);
	ivec2 baseTexel = ivec2(floor(position));
	vec2 blend = position - vec2(baseTexel);
	vec3 viewNormal = mat3(gbufferModelView) * normal;
	float planeScale = 1.0 / (0.02 - viewPosition.z * 0.002);

	vec3 light = vec3(0.0);
	float coveredWeight = 0.0;
	float totalWeight = 0.0;

	for (int tap = 0; tap < 4; ++tap) {
		ivec2 offset = ivec2(tap & 1, tap >> 1);
		ivec2 sampleTexel = clamp(baseTexel + offset, ivec2(0), traceSize - 1);

		vec4 geometry = imageLoad(ptGeometryImage, sampleTexel + currentOffset);
		vec2 uv = (vec2(min(sampleTexel * PT_RESOLUTION + PtJitter(frameCounter), ivec2(renderSize) - 1)) + 0.5) / renderSize;
		#ifdef JITTER_ENABLED
			uv -= taaOffset * 0.5;
		#endif
		vec3 samplePosition = PtViewPosition(uv, geometry.y, gbufferProjection);

		vec2 bilinear = mix(1.0 - blend, blend, vec2(offset));
		float weight = bilinear.x * bilinear.y + 1e-3;
		weight *= exp(-abs(dot(viewNormal, samplePosition - viewPosition)) * planeScale);
		weight *= pow(max(dot(normal, PtUnpackNormal(geometry.x)), 0.0), 16.0);
		weight += 1e-6;

		vec4 stored = imageLoad(ptFilterImage, sampleTexel);
		totalWeight += weight;
		if (stored.a < 0.0) continue;
		light += stored.rgb * weight;
		coveredWeight += weight;
	}

	if (coveredWeight <= 0.0) return vec4(0.0);
	return vec4(light / coveredWeight, fade * coveredWeight / totalWeight);
}
