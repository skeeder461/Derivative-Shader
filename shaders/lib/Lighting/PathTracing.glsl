#ifndef INCLUDE_PATH_TRACING
#define INCLUDE_PATH_TRACING

#include "/lib/Lighting/PtCommon.glsl"

#define PT_GRID_SIZE textureSize(ptVoxelSampler, 0)
#define PT_CELL_SIZE 8
#define PT_CELL_SLOTS 8
#define PT_MAX_LIGHT_RANGE 15.0

uniform usampler3D ptVoxelSampler;
uniform usampler3D ptLightSampler;

uint ptRandomState;

void PtSeedRandom(in vec2 pixel) {
	ptRandomState = uint(pixel.x) * 1973u + uint(pixel.y) * 9277u + uint(frameCounter) * 26699u;
}

float PtRandom() {
	ptRandomState = ptRandomState * 747796405u + 2891336453u;
	uint word = ((ptRandomState >> ((ptRandomState >> 28u) + 4u)) ^ ptRandomState) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

vec3 PtRandomDirection() {
	float height = PtRandom() * 2.0 - 1.0;
	float angle = PtRandom() * 6.2831853;
	float radius = sqrt(max(1.0 - height * height, 0.0));
	return vec3(radius * cos(angle), height, radius * sin(angle));
}

vec3 PtToGrid(in vec3 playerPosition) {
	return playerPosition + fract(cameraPosition) + vec3(PT_GRID_SIZE / 2);
}

bool PtInside(in ivec3 voxel) {
	return all(greaterThanEqual(voxel, ivec3(0))) && all(lessThan(voxel, PT_GRID_SIZE));
}

struct PtHit {
	bool found;
	float distanceTravelled;
	vec3 position;
	vec3 normal;
	vec3 albedo;
	float lightLevel;
};

PtHit PtTrace(in vec3 origin, in vec3 direction, in float maxDistance, in ivec3 targetVoxel, in bool showSmallLights) {
	int maxSteps = int(min(maxDistance * 1.75, 448.0)) + 3;
	PtHit result = PtHit(false, maxDistance, vec3(0.0), vec3(0.0), vec3(0.0), 0.0);

	direction = mix(direction, vec3(1e-5), lessThan(abs(direction), vec3(1e-5)));
	ivec3 voxel = ivec3(floor(origin));
	ivec3 stepDirection = ivec3(sign(direction));
	vec3 stepLength = abs(1.0 / direction);
	vec3 nextCrossing = (vec3(voxel) + max(vec3(stepDirection), vec3(0.0)) - origin) / direction;

	for (int stepIndex = 0; stepIndex < maxSteps; ++stepIndex) {
		bvec3 crossedAxis = lessThanEqual(nextCrossing.xyz, min(nextCrossing.yzx, nextCrossing.zxy));
		float travelled = min(nextCrossing.x, min(nextCrossing.y, nextCrossing.z));
		nextCrossing += mix(vec3(0.0), stepLength, crossedAxis);
		voxel += stepDirection * ivec3(crossedAxis);

		if (travelled > maxDistance || voxel == targetVoxel || !PtInside(voxel)) break;

		uint data = texelFetch(ptVoxelSampler, voxel, 0).r;
		uint kind = (data >> 24u) & 3u;
		if (kind == 0u) continue;

		vec3 normal = -vec3(stepDirection) * vec3(crossedAxis);

		if (kind == 2u) {
			if (!showSmallLights) continue;
			vec3 nearPlane = (vec3(voxel) + vec3(0.35, 0.0, 0.35) - origin) / direction;
			vec3 farPlane = (vec3(voxel) + vec3(0.65, 0.7, 0.65) - origin) / direction;
			vec3 entry = min(nearPlane, farPlane);
			vec3 leave = max(nearPlane, farPlane);
			float enterAt = max(entry.x, max(entry.y, entry.z));
			if (enterAt > min(leave.x, min(leave.y, leave.z))) continue;
			travelled = enterAt;
		}

		result.found = true;
		result.distanceTravelled = travelled;
		result.position = origin + direction * travelled;
		result.normal = normal;
		result.albedo = pow(unpackUnorm4x8(data).rgb, vec3(2.2));
		result.lightLevel = float((data >> 26u) & 15u);
		break;
	}

	return result;
}

vec3 PtSampleLights(in vec3 origin, in vec3 normal, in int sampleCount, out bool nearbyLights) {
	ivec3 cellCount = PT_GRID_SIZE / PT_CELL_SIZE;
	ivec3 firstCell = max(ivec3(floor((origin - PT_MAX_LIGHT_RANGE) / float(PT_CELL_SIZE))), ivec3(0));
	ivec3 lastCell = min(ivec3(floor((origin + PT_MAX_LIGHT_RANGE) / float(PT_CELL_SIZE))), cellCount - 1);
	ivec3 surfaceVoxel = ivec3(floor(origin - normal * 0.08));
	float cellExtent = dot(abs(normal), vec3(float(PT_CELL_SIZE) * 0.5));

	nearbyLights = false;
	float totalWeight = 0.0;
	float chosenWeight[4];
	float chosenBoost[4];
	vec3 chosenLight[4];
	ivec3 chosenVoxel[4];
	for (int i = 0; i < 4; ++i) {
		chosenWeight[i] = 0.0;
		chosenBoost[i] = 1.0;
		chosenLight[i] = vec3(0.0);
		chosenVoxel[i] = ivec3(0);
	}

	for (int x = firstCell.x; x <= lastCell.x; ++x)
	for (int y = firstCell.y; y <= lastCell.y; ++y)
	for (int z = firstCell.z; z <= lastCell.z; ++z) {
		ivec3 cell = ivec3(x, y, z);
		vec3 cellCorner = vec3(cell * PT_CELL_SIZE);
		vec3 toCell = clamp(origin, cellCorner, cellCorner + float(PT_CELL_SIZE)) - origin;
		if (dot(toCell, toCell) > PT_MAX_LIGHT_RANGE * PT_MAX_LIGHT_RANGE) continue;
		if (dot(normal, cellCorner + float(PT_CELL_SIZE) * 0.5 - origin) + cellExtent < -1.0) continue;

		ivec3 listStart = ivec3(cell.x * (PT_CELL_SLOTS + 1), cell.y, cell.z);
		int lightCount = int(texelFetch(ptLightSampler, listStart, 0).r);
		int storedCount = min(lightCount, PT_CELL_SLOTS);

		for (int slot = 0; slot < storedCount; ++slot) {
			uint entry = texelFetch(ptLightSampler, listStart + ivec3(slot + 1, 0, 0), 0).r;
			ivec3 voxel = cell * PT_CELL_SIZE + ivec3(entry & 7u, (entry >> 3u) & 7u, (entry >> 6u) & 7u);
			float level = float((entry >> 9u) & 15u);

			vec3 toLight = vec3(voxel) + 0.5 - origin;
			float lightDistance = length(toLight);
			if (lightDistance >= level) continue;
			nearbyLights = true;

			float facing = 1.0;
			if (voxel != surfaceVoxel && lightDistance > 0.05) facing = max(dot(normal, toLight / lightDistance), 0.0);

			vec3 color = vec3((entry >> 13u) & 63u, (entry >> 19u) & 63u, (entry >> 25u) & 63u) / 63.0;
			float reach = 1.0 - pow(lightDistance / level, 2.0);
			float falloff = reach * reach / (1.0 + 0.08 * lightDistance * lightDistance);
			vec3 light = color * falloff * facing * level / 15.0;

			float boost = float(lightCount) / float(storedCount);
			float weight = PtLuminance(light) * boost;
			if (weight <= 0.0) continue;

			totalWeight += weight;
			for (int i = 0; i < sampleCount; ++i) {
				if (PtRandom() * totalWeight < weight) {
					chosenWeight[i] = weight;
					chosenBoost[i] = boost;
					chosenLight[i] = light;
					chosenVoxel[i] = voxel;
				}
			}
		}
	}

	vec3 result = vec3(0.0);
	if (totalWeight <= 0.0) return result;

	for (int i = 0; i < sampleCount; ++i) {
		if (chosenWeight[i] <= 0.0) continue;
		vec3 toTarget = vec3(chosenVoxel[i]) + 0.5 + PtRandomDirection() * 0.2 - origin;
		float targetDistance = length(toTarget);
		if (PtTrace(origin, toTarget / targetDistance, targetDistance, chosenVoxel[i], false).found) continue;
		result += chosenLight[i] * chosenBoost[i] / chosenWeight[i];
	}

	return result * totalWeight * PT_LIGHT_STRENGTH / float(sampleCount);
}

float PtSunVisibility(in vec3 origin) {
	vec3 direction = normalize(worldLightVector + PtRandomDirection() * 0.01);
	return PtTrace(origin, direction, 64.0, ivec3(-1), false).found ? 0.0 : 1.0;
}

#ifdef PT_TRACE_PATHS
	bool PtInReflectionRange(in vec3 position) {
		vec3 offset = abs(position - vec3(PT_GRID_SIZE / 2));
		return max(offset.x, offset.z) <= float(PT_VOXEL_DISTANCE) * 0.5 + 1.0;
	}

	bool PtTracePath(in vec3 origin, in vec3 direction, in float skylight, out vec3 radiance, out float firstDistance) {
		vec3 throughput = vec3(1.0);
		radiance = vec3(0.0);
		firstDistance = 0.0;

		#ifdef IS_OVERWORLD
			vec3 sunColor = 64.0 * SUNLIGHT_INTENSITY * texelFetch(colortex5, ivec2(skyCaptureRes.x, 0), 0).rgb;
			vec3 skyColor = SKYLIGHT_INTENSITY * texelFetch(colortex5, ivec2(skyCaptureRes.x, 1), 0).rgb;
		#else
			vec3 skyColor = vec3(0.0);
		#endif

		for (int bounce = 0; bounce < PT_BOUNCES; ++bounce) {
			PtHit hit = PtTrace(origin, direction, float(PT_VOXEL_DISTANCE) * 0.75, ivec3(-1), true);
			if (hit.found && !PtInReflectionRange(hit.position)) hit.found = false;

			if (!hit.found) {
				if (bounce == 0) return false;
				radiance += throughput * skyColor * skylight * max(direction.y * 0.5 + 0.5, 0.0);
				break;
			}

			if (bounce == 0) firstDistance = hit.distanceTravelled;

			if (hit.lightLevel > 0.0) {
				if (bounce == 0) radiance += hit.albedo * hit.lightLevel / 15.0 * PT_LIGHT_STRENGTH * 2.0;
				break;
			}

			origin = hit.position + hit.normal * 0.02;
			bool nearbyLights;
			vec3 incoming = PtSampleLights(origin, hit.normal, 1, nearbyLights) * TORCHLIGHT_BRIGHTNESS;

			#ifdef IS_OVERWORLD
				float sunFacing = dot(hit.normal, worldLightVector);
				if (sunFacing > 0.0) incoming += sunColor * sunFacing * 0.3183099 * PtSunVisibility(origin) * skylight;
			#endif

			if (bounce == PT_BOUNCES - 1) incoming += skyColor * skylight * (hit.normal.y * 0.4 + 0.6);

			radiance += throughput * hit.albedo * incoming;
			throughput *= hit.albedo;
			direction = normalize(hit.normal + PtRandomDirection() * 0.999);
		}

		return true;
	}

	bool PtReflect(in vec3 viewPosition, in vec3 viewRay, in vec3 viewNormal, in float skylight, out vec3 radiance, out float hitDistance) {
		PtSeedRandom(gl_FragCoord.xy);
		vec3 playerPosition = mat3(gbufferModelViewInverse) * viewPosition + gbufferModelViewInverse[3].xyz;
		vec3 worldNormal = mat3(gbufferModelViewInverse) * viewNormal;
		vec3 origin = PtToGrid(playerPosition) + worldNormal * 0.03;

		radiance = vec3(0.0);
		hitDistance = 0.0;
		if (!PtInside(ivec3(floor(origin))) || !PtInReflectionRange(origin)) return false;

		return PtTracePath(origin, mat3(gbufferModelViewInverse) * viewRay, skylight, radiance, hitDistance);
	}
#endif

#endif
