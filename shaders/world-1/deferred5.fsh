#version 450 compatibility


#define IS_NETHER

layout(location = 0) out vec2 specularData;
layout(location = 1) out vec3 sceneData;

uniform sampler2D shadowtex0;

//uniform vec3 fogColor;

in vec2 screenCoord;

flat in vec3 blocklightColor;

//in vec3 worldLightVector;
//in vec3 worldSunVector;

#include "/lib/Head/Common.inc"

#if defined PT_SHADOWS || defined PT_REFLECTIONS || defined COLORED_LIGHTING_ACTIVE
	const float shadowDistanceRenderMul = 1.0;
#else
	const float shadowDistanceRenderMul = 0.0;
#endif
#include "/lib/Head/Uniforms.inc"

//----// STRUCTS //-------------------------------------------------------------------------------//

#include "/lib/Head/Mask.inc"
#include "/lib/Head/Material.inc"

//----// FUNCTIONS //-----------------------------------------------------------------------------//

#include "/lib/Head/Functions.inc"

#ifdef PT_SHADOWS
	#include "/lib/Lighting/PtResolve.glsl"
#endif

#ifdef COLORED_LIGHTING_ACTIVE
	#include "/lib/Lighting/ColoredLight.glsl"
#endif

#include "/lib/Atmosphere/Fogs.glsl"

vec3 NetherLightingColor() {
	vec3 color = BiomeNetherWastesSmooth   * vec3(0.99, 0.34, 0.1) * 0.9;
	color +=	 BiomeWarpedForestSmooth   * vec3(0.79, 0.82, 1.0) * 0.5;
	color +=	 BiomeCrimsonForestSmooth  * vec3(1.0, 0.80, 0.57);
	color +=	 BiomeSoulSandValleySmooth * vec3(0.6, 0.77, 1.0)  * 0.35;
	color +=	 BiomeBasaltDeltasSmooth   * vec3(1.0, 0.78, 0.62) * 2.0;
	return color;
}

//----// MAIN //----------------------------------------------------------------------------------//
void main() {
	ivec2 texel = ivec2(gl_FragCoord.xy);

	float depth = GetDepthFix(texel);

	if (depth < 1.0) {
		vec3 albedoRaw = texelFetch(colortex6, texel, 0).rgb;
		vec3 albedo = SRGBtoLinear(albedoRaw);

		vec4 gbuffer3 = texelFetch(colortex3, texel, 0);

		int materialID = int(texelFetch(colortex7, texel, 0).z * 255.0);
		//int materialIDT = int(texelFetch(colortex1, texel, 0).b * 255.0);

		//MaterialMask materialMask = CalculateMasks(materialID);
		//TranslucentMask materialMaskT = CalculateMasksT(materialIDT);

		if (materialID == 254 || materialID == 35) {
			sceneData = albedo;
			specularData = vec2(1.0, 0.0);
		} else if (materialID == 36) {
			sceneData = albedo * 1.5 + vec3(0.08);
			specularData = vec2(1.0, 0.0);
		} else {
		vec3 viewPos  = ScreenToViewSpace(vec3(screenCoord, depth));

		vec3 worldPos = mat3(gbufferModelViewInverse) * viewPos;
		vec3 worldDir = normalize(worldPos);
		worldPos += gbufferModelViewInverse[3].xyz;

		vec2 mcLightmap = texelFetch(colortex7, texel, 0).rg;
		mcLightmap.g = cube(mcLightmap.g);

		vec3 normal = DecodeNormal(gbuffer3.xy);
		vec3 worldNormal = mat3(gbufferModelViewInverse) * normal;

		vec4 specTex = vec4(UnpackUnorm2x8(gbuffer3.z), UnpackUnorm2x8(gbuffer3.w));
		Material material = GetMaterialData(specTex);
		specTex.x = sqr(1.0 - specTex.x);
		specularData = specTex.xy;

		// Grass points up
		if (materialID == 6 || materialID == 27 || materialID == 28 || materialID == 33) worldNormal = vec3(0.0, 1.0, 0.0);

		float NdotV = saturate(dot(worldNormal, -worldDir));
		float metalMask = oneMinus(material.isMetal * 0.9);

		// Basic light
		sceneData = NetherLightingColor() * metalMask * (worldNormal.y + 3.0) * (BASIC_BRIGHTNESS_NETHER + nightVision * 0.2);

		// AO
		#ifdef SSAO_ENABLED
			float ao = texelFetch(colortex0, texel / 2, 0).a;
			sceneData *= ao;
		#else
			float ao = 1.0;
		#endif

		//torchlight
		#ifdef PT_SHADOWS
			vec4 ptLight = PtResolveLight(worldNormal, viewPos, worldPos);
		#endif

		#include "/lib/Lighting/BlockLighting.glsl"

		sceneData *= albedo;
		sceneData *= mix(vec3(1.0), NetherFogColor() * 0.5, material.isMetal);
		}
	} else {
		specularData = vec2(1.0, 0.0);
	}

	sceneData = clamp16F(sceneData);
}

/* DRAWBUFFERS:04 */
