#ifndef INCLUDE_DYNAMIC_WEATHER
#define INCLUDE_DYNAMIC_WEATHER

#include "/Settings.glsl"

#ifdef DYNAMIC_WEATHER
	uniform int worldDay;
	uniform int worldTime;

	float dayRoll(in int day, in float salt) {
		return fract(sin(float(day % 4096) * 12.9898 + salt) * 43758.5453);
	}

	vec2 dayMood(in int day) {
		float skyRoll = dayRoll(day, 1.7);
		float cloudiness = skyRoll < 0.35 ? -1.0 : (skyRoll < 0.65 ? 0.0 : 1.0);
		float fogginess = dayRoll(day, 9.3) < DYNAMIC_WEATHER_FOG_CHANCE ? 1.0 : 0.0;
		return vec2(cloudiness, fogginess);
	}

	vec2 todaysMood(in float rain) {
		float hour = float(worldTime);
		vec2 mood = mix(dayMood(worldDay), dayMood(worldDay + 1), smoothstep(21000.0, 24000.0, hour));
		float burnOff = smoothstep(3000.0, 9000.0, hour) * (1.0 - smoothstep(18000.0, 23000.0, hour));
		mood.y *= 1.0 - burnOff * 0.55;
		return mood * vec2(DYNAMIC_WEATHER_CLOUDS, DYNAMIC_WEATHER_FOG) * (1.0 - saturate(rain));
	}
#endif

#endif
