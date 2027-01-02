uniform sampler3D clSamplerA;
uniform sampler3D clSamplerB;

vec3 ColoredBlocklight(in vec3 playerPosition, in vec3 normal, in vec3 fallbackColor) {
	ivec3 size = textureSize(clSamplerA, 0);
	vec3 position = playerPosition + fract(cameraPosition) + vec3(size / 2) + normal * 0.5;
	vec3 edge = min(position, vec3(size) - position);
	float fade = saturate(min(edge.x, min(edge.y, edge.z)) / 12.0);
	if (fade <= 0.0) return fallbackColor;

	position -= 0.5;
	ivec3 base = ivec3(floor(position));
	vec3 blend = position - vec3(base);

	vec3 color = vec3(0.0);
	float totalWeight = 0.0;
	for (int i = 0; i < 8; ++i) {
		ivec3 offset = ivec3(i & 1, (i >> 1) & 1, i >> 2);
		ivec3 voxel = clamp(base + offset, ivec3(0), size - 1);
		vec4 stored = (frameCounter & 1) == 0 ? texelFetch(clSamplerA, voxel, 0) : texelFetch(clSamplerB, voxel, 0);
		vec3 axisWeight = mix(1.0 - blend, blend, vec3(offset));
		float weight = axisWeight.x * axisWeight.y * axisWeight.z * stored.a * stored.a;
		color += stored.rgb * weight;
		totalWeight += weight;
	}

	if (totalWeight <= 1e-6) return fallbackColor;
	color /= totalWeight;
	color /= max(dot(color, vec3(0.2126, 0.7152, 0.0722)), 0.25);

	return mix(fallbackColor, color, fade * saturate(totalWeight * 100.0));
}
