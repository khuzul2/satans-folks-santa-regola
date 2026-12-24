// The village houses are old, damp and smoked (MOOD-7). master_world calls house_age() once, after its own grime.
// Only the houses age: tools/world/bake_buildings.gd writes a mark in UV2 of every house vertex, and a mesh without UV2 reads 0.
// Whatever lies below AGE_MARKED is no mark. A house under tiles carries its x with a minus sign: like the inn it ages by day only,
// its night is the one approved before MOOD-7.
//   UV2.x  0 not a house | AGE_WINDOW or AGE_DOOR + metres from the middle of the opening | AGE_PLAIN | AGE_TILES, + 1 where the
//          ridge runs along the house's x | AGE_GABLE | AGE_CHIMNEY | AGE_IRON
//   UV2.y  metres above the head of that opening; for tiles and gables, metres above their foot; for a chimney, metres below its mouth;
//          for thatch marked AGE_CHIMNEY, metres from the chimney that comes out of it
// The inn is built by its own script and carries no mark: its materials set `age_box`, and what stands outside that box ages.
// A material that other unmarked places share also sets `age_box_at`, so that only the inn ages and no church or ruin does.
// Needs noise.gdshaderinc, the uniform albedo_tex and the global g_time_of_day.

group_uniforms house_age;
uniform float age_amount : hint_range(0.0, 1.0) = 0.0;     // 0 = this material does not age
uniform float age_damp_metres = 1.0;                        // how high the damp climbs from the ground
uniform float age_soot : hint_range(0.0, 1.0) = 0.8;       // smoke over windows, doors and round chimney mouths
uniform float age_moss : hint_range(0.0, 1.0) = 0.0;       // moss on slopes: tiles and thatch
uniform float age_day_lift : hint_range(0.0, 2.0) = 0.0;   // stone and timber under low eaves: by day the washed parts get light back
uniform float age_worn : hint_range(0.0, 1.0) = 0.0;       // the better houses (inn, tiles): by day darker, streaked, unlike plaster; their beams get no light back and stay black
uniform bool age_thatch = false;                            // mesh UVs with v up the slope: wet runs, rot, moss from the eave up
uniform vec4 age_box = vec4(0.0);                           // x0, z0, x1, z1 in the building's frame (the inn); 0 = marks only
uniform vec2 age_box_at = vec2(0.0);                        // world x, z of the building the box belongs to; 0 = every user of this material
uniform ivec4 age_box_openings = ivec4(0);                  // its windows and doors, sides z1, z0, x0, x1: bits 0-4 the ground floor's 2 m modules, 5-9 the upper floor's
group_uniforms;

const float AGE_MARKED = 5.0;                              // the bake's marks start at 8; raw kit meshes in the inn bring a UV2 of their own, up to 1.7
const float AGE_WINDOW = 10.0;
const float AGE_DOOR = 14.0;
const float AGE_PLAIN = 20.0;
const float AGE_TILES = 21.0;
const float AGE_GABLE = 24.0;
const float AGE_CHIMNEY = 30.0;
const float AGE_IRON = 40.0;
const float AGE_AT_NEAR = 0.05;                            // metres: only the building itself stands so near its own place
// The .glb turns v round: here v runs DOWN a thatched slope, 1 at the eave, about -3 at the ridge; cut ends 4 to 5, loose wisps 8 to 9.
const float AGE_RIDGE = -2.5;                              // the ridge's saddle lies below this
const float AGE_WISPS = 6.0;                               // the wisps of the fringe lie above this
const float AGE_STOREY = 3.05;                             // where the kit's upper storey begins
const float AGE_WINDOW_HEAD = 2.55;
const float AGE_NIGHT_LIFT = 0.05;                         // under thatch the stains stay at night; lamplit walls get some of the light back
const float AGE_THATCH_NIGHT = 0.42;                       // straw is paler than the tiles it replaced: at night it must not stand out
const float AGE_THATCH_FAR = 2.2;                          // by day, across the square: a roof stands clear of the forest behind it
const float AGE_WORN_TONE = 0.95;                          // sound plaster between the marks, against the clean material
const float AGE_WORN_WET = 0.86;                           // what a streak or the damp takes from it
const float AGE_GABLE_BEAM = 2.50;                         // the kit gable's lower cross beam, metres above its foot
const float AGE_WORN_WOOD = 0.30;                          // by day the beams of a worn house go down with its plaster, so that they stand out as before
const float AGE_FILL_WALL = 0.21;                          // the pale sky's light in the shade of the eaves, by day only
const float AGE_FILL_THATCH = 0.46;
const vec4 AGE_INN_BARE = vec4(-3.42, 4.72, 0.50, 0.58);    // the inn's front: x and y of the middle of its bare wattle, half its size
const vec3 AGE_SOOT = vec3(0.012, 0.011, 0.011);
const vec3 AGE_MOSS = vec3(0.034, 0.045, 0.024);

// The mark of a surface; for a building with an age_box it is worked out here. x = 0: not a house, or indoors.
vec2 age_mark(vec3 at, vec2 mark, vec2 origin) {
	if (mark.x >= AGE_MARKED || age_box == vec4(0.0) || (age_box_at != vec2(0.0) && distance(age_box_at, origin) > AGE_AT_NEAR)) {
		return mark;
	}
	if (at.y > 2.0 * AGE_STOREY) {
		return vec2(AGE_TILES + 1.0, at.y - 2.0 * AGE_STOREY);       // its roof
	}
	int bits;
	float along;
	if (at.z > age_box.w) {
		bits = age_box_openings.x;
		along = at.x - age_box.x;
	} else if (at.z < age_box.y) {
		bits = age_box_openings.y;
		along = at.x - age_box.x;
	} else if (at.x < age_box.x) {
		bits = age_box_openings.z;
		along = at.z - age_box.y;
	} else if (at.x > age_box.z) {
		bits = age_box_openings.w;
		along = at.z - age_box.y;
	} else {
		return vec2(0.0);
	}
	int storey = at.y < AGE_STOREY ? 0 : 1;
	int module = int(floor(along * 0.5));
	if (module < 0 || module > 4 || ((bits >> (module + 5 * storey)) & 1) == 0) {
		return vec2(AGE_PLAIN, 0.0);
	}
	return vec2(AGE_WINDOW + along - 2.0 * float(module) - 1.0, at.y - AGE_STOREY * float(storey) - AGE_WINDOW_HEAD);
}

// Smoke that licked out over an opening, widening and fading as it climbs, and the dirt that ran down from the sill's ends.
float age_opening(vec2 mark, float along) {
	bool door = mark.x > 0.5 * (AGE_WINDOW + AGE_DOOR);
	float off = abs(mark.x - (door ? AGE_DOOR : AGE_WINDOW));
	float up = mark.y;
	float n = nz_value(vec2(along * 3.1, up * 1.7 + 9.0));
	float wide = 0.5 + 0.35 * up + 0.35 * (n - 0.5);
	float plume = (1.0 - smoothstep(wide * 0.45, wide + 0.15, off)) * smoothstep(-0.25, 0.05, up);
	plume *= 1.0 - smoothstep(0.1, 0.95, up + 0.5 * (n - 0.5));
	float drip = 0.0;
	if (!door) {
		float under = -1.45 - up;    // metres below the sill
		float end = (off - 0.6) / 0.16;
		drip = exp(-end * end) * smoothstep(0.0, 0.06, under) * (1.0 - smoothstep(0.2, 1.1, under + 0.7 * (n - 0.5)));
	}
	return max(plume, 0.65 * drip);
}

// One run at most in each strip of wall `wide` metres across. Timber and plaster count their strips differently: no run crosses from one to the other.
float age_runs(float along, float y, float wide) {
	float storey = floor(y / AGE_STOREY);
	float fallen = AGE_STOREY * (storey + 1.0) - y;
	float x = along / wide + 0.35 * nz_value(vec2(along * 0.7, y * 0.9)) + 13.7 * age_day_lift;
	vec2 strip = vec2(floor(x), storey + 5.0);
	float a = nz_hash21(strip);
	float b = nz_hash21(strip + 17.0);
	float c = nz_hash21(strip + 41.0);
	float start = 1.5 * a * a;
	float len = mix(0.35, 2.8, b * b);
	float half_wide = mix(0.10, 0.34, c) * mix(1.0, 0.45, clamp((fallen - start) / len, 0.0, 1.0));
	float off = abs(fract(x) - mix(0.36, 0.64, b));
	return (1.0 - smoothstep(half_wide * 0.3, half_wide, off)) * smoothstep(start - 0.05, start + 0.3, fallen)
			* (1.0 - smoothstep(start + 0.45 * len, start + len, fallen)) * step(0.20, fract(a * 7.0 + c)) * mix(0.55, 1.0, b);
}

// What years of weather leave on limewash, to be read from 10 to 15 m. Age is contrast, not an even coat of dirt: the wall stays pale,
// a few wide ragged streaks hang from the eaves, the gable's cross beam and the sills, damp climbs from the ground, and here and there
// the coat has come off and the wattle shows. A factor for the clean coat's colour.
// The inn's front is little plaster between many windows: fewer streaks, paler between them, one bare patch where the wall is widest.
float age_worn_plaster(vec2 mark, float along, vec3 at, bool inn) {
	float y = at.y;
	float storey = floor(y / AGE_STOREY);
	float fallen = AGE_STOREY * (storey + 1.0) - y;
	if (mark.x > AGE_GABLE - 0.5 && mark.x < AGE_GABLE + 0.5) {
		storey = 7.0;
		fallen = AGE_GABLE_BEAM - mark.y;
	}
	float hair = 0.6 * nz_value(vec2(along * 11.0, y * 0.7 + storey * 7.0)) + 0.4 * nz_value(vec2(along * 23.0, y * 1.3));   // single rivulets
	float x = along / 1.25 + 0.30 * nz_value(vec2(along * 0.9, y * 0.7));      // one streak at most in each 1.25 m
	float strip = floor(x);
	float a = nz_hash21(vec2(strip, storey + 34.0));
	float b = nz_hash21(vec2(strip + 23.0, storey + 34.0));
	float c = nz_hash21(vec2(strip + 57.0, storey + 34.0));
	float len = 1.2 + 1.0 * b;
	float wide = (0.30 + 0.20 * c) * (1.0 - 0.35 * clamp(fallen / len, 0.0, 1.0));
	float off = abs(x - strip - (0.40 + 0.20 * b)) + 0.10 * (hair - 0.5);
	float wet = step(inn ? 0.35 : 0.08, a) * step(0.0, fallen) * (1.0 - smoothstep(wide * 0.35, wide * 1.15, off)) * (1.0 - smoothstep(0.50 * len, len, fallen + 0.9 * (hair - 0.5)));
	if (mark.x < 0.5 * (AGE_WINDOW + AGE_DOOR)) {
		float under = -1.45 - mark.y;                 // metres below the sill
		float across = mark.x - AGE_WINDOW;
		float window = floor(along - across + 0.5);
		float reach = 0.6 + 0.9 * nz_hash21(vec2(window + 3.0, storey + 31.0));
		float sill = 1.0 - smoothstep(0.10, 0.34, abs(abs(across) - 0.60) + 0.12 * (hair - 0.5));
		sill = max(sill, step(0.5, nz_hash21(vec2(window + 11.0, storey + 31.0))) * (1.0 - smoothstep(0.05, 0.30, abs(across - 0.1) + 0.12 * (hair - 0.5))));
		wet = max(wet, sill * smoothstep(-0.05, 0.08, under) * (1.0 - smoothstep(0.35 * reach, reach, under + 0.7 * (hair - 0.5))));
	}
	wet *= 0.78 + 0.34 * hair;
	float damp = 1.0 - smoothstep(0.35, 1.2, y + 0.8 * (nz_fbm2(vec2(along * 0.9, y * 0.5 + 60.0)) - 0.5) + 0.25 * (hair - 0.5));
	wet = clamp(max(wet, 0.92 * damp), 0.0, 1.0);
	float bare = smoothstep(0.57, 0.60, nz_fbm2(vec2(along * 0.75, y * 0.9) + 83.0) + 0.12 * (nz_value(vec2(along, y) * 6.0) - 0.5));
	if (inn && at.z > age_box.w) {
		vec2 off_patch = (at.xy - AGE_INN_BARE.xy) / AGE_INN_BARE.zw;
		bare = 1.0 - smoothstep(0.93, 1.0, length(off_patch) + 0.9 * (nz_fbm2(at.xy * 1.9 + 5.0) - 0.5) + 0.25 * (nz_value(at.xy * 8.0) - 0.5));
	}
	if (inn) {
		bare *= step(age_box.w, at.z);               // one place, not one on every side
	}
	float wattle = 0.30 + 0.30 * nz_value(vec2(along * 2.0, y * 9.0)) + 0.16 * nz_value(vec2(along, y) * 14.0);
	float tone = (inn ? 1.18 : AGE_WORN_TONE) - 0.16 * smoothstep(0.3, 0.75, nz_fbm2(vec2(along * 0.4, y * 0.5 + 7.0)));
	wattle *= inn ? 0.55 : 1.0;                      // its wall stands in full light
	return tone * (1.0 - AGE_WORN_WET * wet) * mix(1.0, wattle, bare);
}

// Ages the surface; gives back how much of its colour the sky lights in the shade (0 at night).
float house_age(vec3 at, vec3 nrm, vec2 uv, vec2 uv2, vec2 origin, float dist, inout vec3 albedo, inout float rough, inout float gloss) {
	if (age_amount <= 0.0) {
		return 0.0;
	}
	bool tiled = uv2.x < 0.0;
	bool inn = abs(uv2.x) < AGE_MARKED;               // whatever ages without a mark is the inn
	vec2 mark = age_mark(at, vec2(abs(uv2.x), uv2.y), origin);
	if (mark.x < AGE_MARKED) {
		return 0.0;
	}
	float k = age_amount;
	float soiled = 1.0;
	if (tiled || inn) {
		soiled = smoothstep(4.8, 6.0, g_time_of_day) * (1.0 - smoothstep(19.0, 20.5, g_time_of_day));
		if (soiled <= 0.0) {
			return 0.0;
		}
		k *= soiled;
	}
	float day = smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day));
	if (mark.x > AGE_IRON - 1.0) {
		albedo *= mix(1.0, 0.34, k * day);            // rusted black; by night the lamp in it shows it as before
		return 0.0;
	}
	float house = nz_hash21(floor(origin * 0.37));
	float shift = house * 57.0;                       // two equal houses never wear alike
	float slope_wet = 0.0;
	float flank = 1.0;
	if (age_thatch) {
		// the tile must not be read across a roof: a second cut of it, one course lower, comes and goes
		// On a hip uv jumps from one side's straw to the next: there everything counted along uv fades to its mean, or it ends in a hard edge.
		flank = smoothstep(0.0, 0.5, abs(abs(nrm.x) - abs(nrm.z)) / (abs(nrm.x) + abs(nrm.z) + 0.01));
		float swap = mix(0.5, smoothstep(0.35, 0.65, nz_value(uv * vec2(0.9, 1.3) + shift)), flank);
		vec3 other = texture(albedo_tex, vec2(uv.x * 0.83 + 0.37 + house, uv.y + 0.5)).rgb;
		vec3 own = texture(albedo_tex, uv).rgb;
		// across the square the courses would read as a weave: there a third cut, drawn out down the slope, leaves long straws and no bands
		float drawn = day * smoothstep(9.0, 20.0, dist);
		vec3 longs = texture(albedo_tex, vec2(uv.x * 1.07 + 0.21 + house, uv.y * 0.19 + 0.4)).rgb;
		albedo *= mix(mix(own, other, swap), longs, drawn) / max(own, vec3(0.02));
		float tone = mix(0.5, nz_fbm2(uv * vec2(0.35, 0.5) + shift + 3.0), flank);
		albedo *= 1.0 + k * (1.5 * (tone - 0.5) + 0.35 * (house - 0.5));
		// rain runs down the slope in dark lanes: broad ones that wander, thin ones between
		float broad = mix(0.3, smoothstep(0.52, 0.80, nz_value(vec2(uv.x * 1.15 + 0.25 * nz_value(uv * 1.7), uv.y * 0.16) + shift)), flank);
		float thin = mix(0.2, smoothstep(0.60, 0.85, nz_value(vec2(uv.x * 5.3, uv.y * 0.35) + shift * 1.7)), flank);
		albedo *= 1.0 - k * clamp(0.50 * broad + 0.28 * thin * (1.0 - 0.6 * drawn), 0.0, 0.7);
		// the upper slope stays wet and dark; the lowest metre, where the straw is thin, dries paler
		float low = 1.0 - smoothstep(0.0, 0.75, uv.y + 0.5 * flank * (nz_value(uv * vec2(2.3, 1.0) + shift) - 0.5));
		// the dark of the upper slope runs out ragged into the pale straw
		float rim = uv.y < AGE_RIDGE ? 0.0 : smoothstep(0.0, 0.34, uv.y + 0.26 * (nz_value(vec2(uv.x * 9.0, uv.y * 1.5)) - 0.5));
		if (uv.y < AGE_RIDGE) {
			albedo *= 1.0 - k * (0.22 + 0.45 * smoothstep(0.35, 0.7, nz_value(at.xz * 1.3 + shift)));
		} else {
			albedo *= (1.0 - 0.38 * k * low) * (1.0 - 0.22 * k * day * (1.0 - rim));
			albedo *= 1.0 - 0.45 * k * smoothstep(0.17, 0.5, -uv.y);
		}
		bool wisp = uv.y > AGE_WISPS;
		albedo *= wisp ? 1.0 - 0.25 * k * day : 1.0;           // they stand proud of the eave and catch more light than the straw behind
		albedo *= mix(AGE_THATCH_NIGHT, 1.0, day);
		// by day the straws show one by one, bleached grey, with a few pale worn streaks
		float straw = dot(mix(own, longs, drawn), vec3(0.333)) / max(dot(textureLod(albedo_tex, uv, 5.0).rgb, vec3(0.333)), 0.01);
		straw = wisp ? min(straw, 1.0) : straw;
		straw = mix(straw, 1.0, 0.55 * drawn);                // far off single straws would stand as stripes
		float worn = smoothstep(0.62, 0.86, nz_value(vec2(uv.x * 3.1, uv.y * 0.55) + shift + 71.0)) * (1.0 - low) * flank;
		float far = smoothstep(10.0, 34.0, dist);             // over a long stretch, so that nobody sees it change while walking
		vec3 bleached = mix(albedo, vec3(dot(albedo, vec3(0.333))), 0.45) * clamp(pow(straw, 0.9), 0.35, 2.2) * (0.40 + 0.50 * worn * (1.0 - 0.7 * far)) * (1.0 - 0.32 * g_wetness) * (1.0 + AGE_THATCH_FAR * far * mix(0.2, 1.0, rim));
		albedo = mix(albedo, bleached, k * day);
		if (mark.x > AGE_CHIMNEY - 1.0) {
			float near = 1.0 - smoothstep(0.55, 2.1, mark.y + 0.9 * (nz_value(at.xz * 1.9 + at.y) - 0.5));
			albedo = mix(albedo, AGE_SOOT, 0.72 * k * near);
		}
	} else {
		float along = at.x + at.z + shift;             // the walls lie along the building's axes
		float lifted = 1.0 - age_worn;                 // a worn house's beams get no light back
		vec3 coat = albedo;
		float side = 1.0 - smoothstep(0.35, 0.75, abs(nrm.y));
		// rain from the eaves: single runs, each with its own start, width and length, begun anew at every storey's beam
		float run = max(age_runs(along, at.y, 0.62), 0.8 * age_runs(along + 31.0, at.y, 0.23));
		// between the runs the wall is washed paler: age is contrast, a wall in shade must not go black
		albedo *= 1.0 + k * side * (-0.16 * day * lifted - 0.62 * run);
		// old patches where the coat fell or was mended
		float patched = nz_fbm2(vec2(along * 0.9, at.y * 1.1) + 31.0);
		albedo *= 1.0 - 0.30 * k * side * smoothstep(0.58, 0.64, patched);
		// damp out of the ground: a ragged dark foot with a faint tide mark, nearly black green in the last hand's width
		float edge = age_damp_metres * (0.45 + 1.1 * nz_fbm2(vec2(along * 0.75, 2.0)));
		float damp = 1.0 - smoothstep(edge * 0.55, edge, at.y);
		float tide = damp * smoothstep(edge * 0.5, edge * 0.8, at.y);
		albedo *= 1.0 - k * side * clamp(0.58 * damp + 0.20 * tide, 0.0, 0.8);
		float foot = 1.0 - smoothstep(0.1, 0.5, at.y + 0.35 * (nz_value(vec2(along * 2.9, at.y * 2.0)) - 0.5));
		albedo = mix(albedo, AGE_MOSS * 0.8, 0.6 * k * side * foot);
		if (age_worn > 0.0 && age_day_lift > 0.0) {
			albedo *= 1.0 - AGE_WORN_WOOD * age_worn * k * day * side;
		} else if (age_worn > 0.0) {
			float worn = age_worn * k * day * side;       // at night this plaster carries the house: nothing is taken from it
			coat = mix(coat, vec3(dot(coat, vec3(0.333))), 0.35);
			albedo = mix(albedo, coat * age_worn_plaster(mark, along, at, inn), worn);   // instead of the stains above, not on top of them
		}
		albedo *= 1.0 + AGE_NIGHT_LIFT * k * (1.0 - day) * side;
		albedo *= 1.0 + 0.12 * age_day_lift * lifted * k * day * side * (1.0 - 0.75 * run) * (1.0 - 0.6 * damp);
		if (age_moss > 0.0 && mark.x > AGE_TILES - 0.5 && mark.x < AGE_CHIMNEY - 1.0) {   // not the timber of the same roof
			// tiles: single ones slipped, broken or gone, rain in dark lanes down the slope, years of leaf dirt at the foot
			float across = (mark.x > AGE_TILES + 0.5 ? at.x : at.z) + shift;
			vec2 tile = floor(vec2(across / 0.53, mark.y / 0.34 + 0.35 * nz_hash21(vec2(floor(across / 0.53), 3.0))));
			float one = nz_hash21(tile + 11.0);
			float bold = inn ? 1.0 : 0.0;              // the inn's roof is one long even sheet seen from the road: its marks must carry
			albedo *= 1.0 + k * (0.55 * (nz_hash21(tile) - 0.5) + (one > 0.95 ? 0.5 : 0.0));
			albedo = mix(albedo, AGE_SOOT, 0.9 * k * step(one, 0.035 + 0.02 * bold));
			float lane = smoothstep(0.46, 0.74, nz_value(vec2(across * 0.95 + 0.4 * nz_value(vec2(across, mark.y) * 1.3), mark.y * 0.13 + 2.0)));
			lane = max(lane, 0.6 * smoothstep(0.55, 0.8, nz_value(vec2(across * 4.1, mark.y * 0.3 + 9.0))));
			float foot_dirt = 1.0 - smoothstep(0.1, 1.5, mark.y + 0.9 * (nz_value(vec2(across * 1.6, mark.y)) - 0.5));
			albedo *= 1.0 - k * mix(0.35, 1.0, day) * clamp((0.62 + 0.22 * bold) * lane + 0.45 * foot_dirt, 0.0, 0.85);
			// what one sees of these dark slates by day is mostly the sky in them: the wet dirty lanes lose it, the washed ones between are pale
			float dirt = max(lane, 0.8 * foot_dirt);
			gloss *= max(1.0 - 1.3 * bold * k * day * dirt, 0.0);
			albedo *= 1.0 + 1.9 * bold * k * day * (1.0 - dirt);
			slope_wet = (0.10 + 0.06 * bold) * lane + 0.08 * foot_dirt;
		}
		float soot = 0.0;
		if (mark.x > AGE_CHIMNEY - 1.0) {
			soot = 1.0 - smoothstep(0.2, 2.2, mark.y + 0.9 * (nz_value(vec2(along * 4.0, at.y * 0.8)) - 0.5));
		} else if (mark.x < AGE_PLAIN - 1.0) {
			soot = age_opening(mark, along);
		}
		soot *= soiled;
		albedo = mix(albedo, AGE_SOOT, clamp(soot * age_soot, 0.0, 0.85));
		rough = mix(rough, 1.0, 0.5 * k * max(damp * side, soot));
	}
	if (age_moss > 0.0) {
		// cushions of moss: low on the slope and in the wet lanes, never an even coat
		float slope = smoothstep(0.25, 0.5, nrm.y);
		// on straw it is counted along the slope: across the house it would run down one side of a roof in straight bands
		float n = nz_fbm2(age_thatch ? uv * vec2(1.3, 1.1) + shift : at.xz * 0.85 + at.y * 0.6 + shift) + 0.22 * (nz_value(at.xz * 6.0 + at.y * 4.0) - 0.5);
		float bias = age_thatch ? 0.10 * (1.0 - smoothstep(0.3, 2.2, uv.y)) : 0.07 + slope_wet;
		n = mix(0.45, n, flank);
		float moss = smoothstep(0.52, 0.66, n + bias) * slope * age_moss * soiled;
		vec3 cushion = AGE_MOSS * (0.75 + 0.8 * nz_value(at.xz * 17.0 + at.y * 11.0));
		if (age_thatch) {
			cushion = mix(cushion, albedo * vec3(0.50, 0.60, 0.46), mix(0.75, 1.0, day));      // a faint darker green-grey in the straw
		}
		albedo = mix(albedo, cushion, moss);
		rough = mix(rough, 1.0, moss);
	}
	return (age_thatch ? AGE_FILL_THATCH : AGE_FILL_WALL * (age_day_lift > 0.0 ? mix(1.0, 0.15, age_worn) : 0.15) * (1.0 - smoothstep(0.35, 0.75, abs(nrm.y)))) * k * day * day * (1.0 - (age_thatch ? 0.15 : 0.0) * g_wetness);
}
