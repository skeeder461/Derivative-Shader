#ifndef INCLUDE_PT_COMMON
#define INCLUDE_PT_COMMON

#ifdef IS_NETHER
	#define PT_LIGHT_STRENGTH 14.0
#else
	#define PT_LIGHT_STRENGTH 2.5
#endif

ivec2 PtJitter(in int frame) {
	#if PT_RESOLUTION == 2
		const ivec2 offsets[4] = ivec2[4](ivec2(0, 0), ivec2(1, 1), ivec2(1, 0), ivec2(0, 1));
		return offsets[frame & 3];
	#else
		return ivec2(0);
	#endif
}

vec3 PtViewPosition(in vec2 uv, in float viewDepth, in mat4 projection) {
	return vec3((uv * 2.0 - 1.0 + projection[2].xy) * viewDepth / vec2(projection[0].x, projection[1].y), -viewDepth);
}

float PtPackNormal(in vec3 normal) {
	vec2 packedNormal = floor(clamp(EncodeNormal(normal), 0.0, 1.0) * 1023.0 + 0.5);
	return packedNormal.x + packedNormal.y * 1024.0;
}

vec3 PtUnpackNormal(in float packedNormal) {
	return DecodeNormal(vec2(mod(packedNormal, 1024.0), floor(packedNormal / 1024.0)) / 1023.0);
}

float PtLuminance(in vec3 color) {
	return dot(color, vec3(0.2126, 0.7152, 0.0722));
}

#endif
