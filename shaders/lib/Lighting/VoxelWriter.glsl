attribute vec4 at_midBlock;
attribute vec2 mc_midTexCoord;

uniform int renderStage;
uniform int frameCounter;
uniform sampler2D tex;

layout(r32ui) uniform uimage3D ptVoxelImage;
layout(r32ui) uniform uimage3D ptLightImage;

vec3 PtLightColor(in int blockId, in vec3 textureColor) {
	if (blockId == 10021 || blockId == 10023) return vec3(1.0, 0.52, 0.22);
	if (blockId == 10024) return vec3(0.65, 0.88, 1.0);
	if (blockId == 10025) return vec3(1.0, 0.12, 0.05);
	if (blockId == 10026) return vec3(0.2, 0.7, 1.0);
	return textureColor / max(max(textureColor.r, textureColor.g), max(textureColor.b, 0.05));
}

void PtStoreVoxel(in vec3 playerPosition, in vec3 tintColor) {
	bool isTerrain = renderStage == MC_RENDER_STAGE_TERRAIN_SOLID
		|| renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT
		|| renderStage == MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED;
	if (!isTerrain) return;

	vec3 blockCenter = playerPosition + at_midBlock.xyz / 64.0;
	ivec3 gridSize = imageSize(ptVoxelImage);
	ivec3 voxel = ivec3(floor(blockCenter + fract(cameraPosition))) + gridSize / 2;
	if (any(lessThan(voxel, ivec3(0))) || any(greaterThanEqual(voxel, gridSize))) return;

	int blockId = int(mc_Entity.x);
	int lightLevel = int(clamp(at_midBlock.w + 0.5, 0.0, 15.0));
	vec4 average = textureLod(tex, mc_midTexCoord, 4.0);

	bool blocksLight = average.a > 0.55;
	if (lightLevel == 0 && !blocksLight) return;

	vec3 color = average.rgb * tintColor;
	vec3 storedColor = lightLevel > 0 ? PtLightColor(blockId, color) : color;
	uint kind = lightLevel == 0 ? 1u : (blocksLight ? 3u : 2u);
	uint data = (packUnorm4x8(vec4(storedColor, 0.0)) & 0xFFFFFFu) | (kind << 24u) | (uint(lightLevel) << 26u);

	uint previous = imageAtomicExchange(ptVoxelImage, voxel, data);
	if (previous != 0u || lightLevel == 0) return;

	ivec3 cell = voxel / 8;
	ivec3 listStart = ivec3(cell.x * 9, cell.y, cell.z);
	uint slot = imageAtomicAdd(ptLightImage, listStart, 1u);
	if (slot >= 8u) {
		uint pick = (uint(voxel.x) * 73856093u ^ uint(voxel.y) * 19349663u ^ uint(voxel.z) * 83492791u ^ uint(frameCounter) * 2654435761u) % (slot + 1u);
		if (pick >= 8u) return;
		slot = pick;
	}

	uvec3 local = uvec3(voxel & 7);
	uvec3 packedColor = uvec3(clamp(storedColor, 0.0, 1.0) * 63.0 + 0.5);
	uint entry = local.x | (local.y << 3u) | (local.z << 6u) | (uint(lightLevel) << 9u)
		| (packedColor.r << 13u) | (packedColor.g << 19u) | (packedColor.b << 25u);
	imageStore(ptLightImage, listStart + ivec3(int(slot) + 1, 0, 0), uvec4(entry));
}
