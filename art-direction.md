# Art Direction: Satan's Folks: Santa Regola

How the game looks and sounds, which library assets become what, and how the missing ones get made. Design: [game-design.md](game-design.md). Code and tools: [architecture.md](architecture.md). Order of work: [implementation-plan.md](implementation-plan.md).

Names, sizes and triangle counts of **library** assets below were read from the library index at commit `b632f9e` on 2026-12-17. They describe the raw material, not what the game shows: that follows §1.1.

**What is locked:** only §1 and the first bullets of §10 and §11 restate the GDD. Everything else is decided here and may be tuned, with or without a **◆**.

---

## 1. The look

**70% PBR, 30% woodcut.** Detailed, weathered models of film quality (§1.1) lit by modern physically based light. Wet mud, cold fog, tallow amber and wet crimson do most of the work. The woodcut part is restrained: painterly albedo, chiselled normals, charcoal hatching in shadow, ink only in crevices and only up close.

| Do | Never |
|---|---|
| Worn edges, readable silhouettes, sharply sculpted faces | Smooth toy shapes, low-poly facets, big cartoon eyes, bright flat colour |
| Roughness and wetness that behave physically | Photo scans on crude meshes, scans left as clean and bright as they came |
| Hatching that lives in shadow and fades with distance | Comic-book outlines around everything |
| One warm light against cold dark | Evenly lit night scenes |
| Damage, mud, soot, repair marks | Clean or new-looking surfaces |

**Squint test:** at 25% size a frame should read as a dark engraving with one or two warm or red accents. **Silhouette test:** every enemy type is identifiable as a black shape at 20 m.

### 1.1 Film quality from the first version

**The human, 2026-12-29: whatever is built from now on has all the graphics improvements directly, and any new model is of that high quality.** There is no simple version first and a better one later. What the game already has is the bar: a new person, animal, thing or place stands beside today's without looking older. This replaces the low-poly budgets these documents started with.

| New | Comes with, from its first version | Made with | Today's size |
|---|---|---|---|
| **Person or human enemy** | Skin, cloth and worn metal at 4096 px; hair and beard as fine strands; a face that blinks, fears, hurts and screams, with a resting look of its own (`FaceMovesTuning.looks`), lips that follow the voice (`TalkVoice`), head and eyes that turn (`Gaze`); skirts, cloaks and long hair that swing; feet that find the ground (`FeetOnGround`); breath in the cold; the thirteen cuts; a light body for the distance | `tools/forge/people`, one recipe per person | 60,000 triangles, 82,000 at most; light body 16,000 at most |
| **Animal or beast** | Real fur, feathers or mane as cards, a skeleton that suits its gait, gaits and habits of its own, feet that stand still while they carry weight, wounds if it can be fought | `tools/forge/beasts`, `dogs`, `birds`, `hoofed` | Hen and raven 17,000 to 19,000, wolf 39,000, dog 63,000, horse 80,000 |
| **Thing or weapon** | Its own shape down to nails, splits and worn edges, no box with a picture on it; surfaces from scans, dirty and used; shadow where it meets the ground | `tools/forge/props`, `weapons`, `furs`, `hearth` | 150 to 15,000; what the hand holds about 9,000, 24,000 at most |
| **Building** | Forged walls, frames, shutters, doors and roof over the builder's grid; smoke if it has a hearth; its shade from the grey sky baked (`tools/forge/sky`) | `tools/forge/houses` | See its README |
| **Room** | Forged furniture and hearth, and the light its walls and floor throw back, baked | `tools/forge/rooms`, `furs`, `hearth` | See its README |
| **Ground, rock, plant** | Relief and loose things on the ground, plants from real leaves, needles and bark, lighter levels far off | `tools/forge/ground`, `forest`, the vegetation recipe | Trees up to 9,200 near |
| **Light, weather, effect** | Seen on Low, High and Cinematic; motion blur, focus and grain left on | §2, §10 | §9 |

- **A kit's piece is a place holder.** It may say where a thing stands and what is solid. What the player sees is ours.
- **Finer is not cleaner.** Mud, soot, wear and darkness come with the detail. A model that looks new, polished or bright is not finished (§2).
- **Reuse before building.** The tools above already hold the improvements, so a new recipe gets them without extra work. When a tool learns something new, what it made before gets it too, or a task says so.
- **Old meets new.** Who changes a thing of the old quality for another reason brings it up to this bar in the same task, or adds a task for it to `tasks.csv`.
- **Fine detail must pay its way:** the frame budget of §9 holds. Save with lighter levels, shadow masks and shared textures, not with a cruder model near the player.
- **Shown before it goes in:** pictures from the game, by day and by night, close and from about 10 m, beside what stood there before (§13).

## 2. Colour and light

### 2.1 Palette ◆

| Role | Hex | Use |
|---|---|---|
| Ink | `#0E0D0F` | Darkest value; hatching |
| Soot | `#1E1C1D` | Timber, night shapes |
| Wet mud | `#3A2F26` | Ground |
| Damp stone | `#5A5A57` | Church, walls, cave |
| Ash plaster | `#8C857A` | Houses |
| Fog blue | `#6E7B86` | Day fog, moonlight |
| Pine black-green | `#232B25` | Forest |
| Tallow amber | `#D98A3A` | Flame and window light only |
| Arterial red | `#8E0F14` | Fresh blood only |
| Dried blood | `#3D1412` | Old blood, accents |
| Sulphur | `#A79B3C` | Demons and blight only |

Amber, red and sulphur are reserved. Nothing else in the world may use them above 35% saturation.

**What the player sees is nearly black and white, except blood and fire** (2.3): the palette above is what surfaces are painted with, and the grade keeps its red and amber whole. **Outdoors a touch of colour is left besides** (MOOD-21, decided 2026-12-30: the scenes outside looked too grey beside the films): warm brown in thatch, wood, stone and soil, green in the vegetation and the day's mist, blue in the night. A touch, about a fifth less than the films have: slate mud, coats and shade stay as good as grey, and nothing but blood and fire may catch the eye by its colour.

**On people and enemies only blood, fire, demon embers and Cede keep colour** (decided 2026-12-23). Fresh and dried blood, open wounds, lash marks and sores are red; glowing demon cracks and glowing eyes are fire, and round the cracks a demon's charred skin glows dark red (decided 2026-12-23: this is the one exception to the grey rule, do not grey it). Clothes, cloaks, crests, dyed sleeves, straw, hair, wood and metal are painted grey, or so dull that the grade turns them grey (saturation under 15% where a red or yellow cloth used to be). Rank and material are told by light and dark instead: the brigands' leader wears an ash-pale cloak over dark clothes, straw is light stalks over dark gaps. The light of a flame may still warm any of them.

**People by day, after the reference film still** (VIS-29, decided 2026-12-23; light, colour and material only, never a face). Living skin is the brightest thing of a person, its face at least 1.4 times the value of the largest garment, with a faint weathered warmth (on screen hue 30 to 45, saturation 0.10 to 0.15, the face more than the hands; never pink or orange, and no brighter than about 0.55 at noon), so the living and the dead are told apart at once: the Struck, the Revived, shades and straw men get none, their skin stays cold grey. Cloth is thick felted wool in cool grey (saturation about 0.08), each person in a grey of their own (dark, mid or pale; the watchman the darkest, nobody more than a twentieth darker than he is) with hood, tunic and skirt set apart, value 0.13 to 0.22 by day, large areas mostly 0.13 to 0.17, pale only in small pieces (a linen wimple stays linen), a fine short nap that reads at 2 to 4 m, soft light on the edges of folds and no shine. Leather is darker than the wool; its trace of brown (saturation 0.12 to 0.18) shows where the light reaches it, and in dim light the grade leaves it grey. Brass and bone keep a trace of dull yellow (up to 0.13). Belts of the dead and of straw men stay as painted. A villager killed by day keeps the warm skin for now: the body is fresh. Night and lantern light show people as before. Painted brows are hair, not skin. Blood is red in every light and the only red on a person: by day it takes the colours of the blood on blades, soaked along the weave with a darker core, never black. Demons' dark red skin and the leader's grey cloak are not touched.

### 2.2 Light through the cycle ◆

| Phase | Key light | Fog | Notes |
|---|---|---|---|
| Dawn | Low, `#B0AAA6` (hardly any colour), weak | Thick, 60 m visibility | Reveals last night's blood |
| Day | Overcast, soft and weak | 220 m | Pale sky, the brightest thing in the frame, under a heavy, torn cloud cover (LOOK-7, from a photographed one, without colour); its mean brightness is the hour's; dark ground; no sun disc, no sun patches |
| Dusk | `#827A77` (hardly any colour) sinking to `#3F4A5C` | 120 m | Windows light one by one |
| Night | Moon `#7F93AD`, about 0.5% of day | 45 m, light sources to 60 m | Playable without a light, but only just; a low pale glow behind the mist (below). On a moonlit night (LOOK-6: about one in three, clear weather only) the full moon stands behind torn clouds that glow round it; it lights nothing more than before |

**Night glow** (MOOD-2; `LightTuning.night_*`, 19:00 to 05:12): the depth fog begins at 15 m and thickens into a cold pale grey by 72 m, and the sky is paler at its foot, never darker than the fog before it. Trees and figures stand dark against it; the ground stays almost black and the ambient light is not raised. A dark road frame's median is about a third above the old night, no more. Less in rain (0.7), little in a storm (0.4), none in fog weather or a combat mist, which keep their own nights. "Dark enough to be scary" wins every conflict. The pale far fog of the morning stays until 9:30, fades into the plain day fog by 10:30, and never steps (`LightTuning.fog_pale_*`).

**One pale thing** (LOOK-9; owner, 2026-12-23). At night, beyond lantern and lamp light, four kinds of enemy are a dark body with one part that catches the faint light of the sky: the Revived a hand, the penitent a shoulder, the demon its horns, the shade a long-clawed hand (the cross-bearer and the Revived's elite likewise). The player sees a pale fleck moving first, then understands what it belongs to. Cold grey, shaped by the light, never glowing: about 0.10 to 0.16 displayed on the part against 0.03 to 0.05 on the body (the Revived and the penitent, forged pale, are darkened for it, and get their own look back while they wind up and strike). Gone by day and in lamp light; fog dims it as it dims the body; the veil of Red Eyes in the Night hides it (eyes only). Looks only: stealth, sight and attack warnings do not change. A separate overlay (`shaders/pale_detail.gdshader`, `src/render/pale_detail.gd`), which part and how bright on each `ArchetypeDef`, shared numbers in `content/light/pale_detail_tuning.tres`. It reads against dark ground and dark walls; against a surface as bright as itself (a moonlit wall of the yard) it does not.

**The Shadow grades the world** ◆: 1 neutral; 2 fog +10%; 3 slight green in shadows, crows gather; 4 desaturated, amber turns dirtier; 5 fog lies low and moves against the wind; 6 the sky is dark red-brown and the moon is gone.

### 2.3 Grade and film ◆

One 3D colour table (`MoodGrade`, values in `content/light/mood_tuning.tres`), applied after the tonemap, never to the interface; the Dream keeps its own look. The tables are baked (`content/light/mood_tables.res`, `tools/capture/bake_mood_tables.tscn`; bake again after changing the grade) and all made at loading.

- 80% black and white, not tied to Shadow. Grey from linear light `0.04 R + 0.56 G + 0.40 B`; tint `(0.94, 1.02, 1.00)` by day, `(0.80, 0.98, 1.10)` by night (grey x1.15; pale greys instead x0.82 and hardly blue, so that linen and eye whites do not light up), blended over dusk and dawn. Below value 0.10 to 0.32 nothing outside the masks keeps any colour.
- **Outdoors** (MOOD-21, `MoodGrade.grade_outside`) that grey gets a film tone at the same brightness. All numbers here are the full tone; `film_share` 0.65 of it is seen, the paint and the green air too (owner, 2026-12-30: "a bit less" than the whole): by day slate `(0.925, 1.018, 0.985)` in the shadows, olive `(0.947, 1.019, 0.970)` in the middle, pale cream `(0.975, 1.012, 0.962)` in the sky; at night indigo `(0.87, 0.965, 1.14)` in the dark and teal `(0.77, 1.025, 1.08)` where mist is lit, while linen and the whites of eyes stay hardly blue. On top a part keeps a share of its own colour: warm ones at hue 28 to 56 with saturation 0.165 at most (less in the brightest, and without most of the film tone, so that faces stay pale and do not turn olive), greens at hue 84 to 125 with 0.12, blues with 0.12; at night half of the warm and the green. Thatch and the village's wood are painted in greys for the rooms; `OutdoorPaint` (`MoodTuning.outdoor_paint`) gives them a warmer paint while the camera is outdoors. By day the whole picture turns a touch greener in the churchyard and in the woods, `green_air` `(0.94, 1.02, 1.01)`: `FilmPass` lays it over the graded picture by where the camera stands (all of it within 18 m of the graves' middle, 0.6 of it from 125 m off the well, none on the square, in the lanes, in rooms or at night).
- Blood red stays and is made richer: hue 340 to 6, saturation 0.36 to 0.54, value 0.055 to 0.10; blood materials carry that saturation themselves and lean to the cold side of red. Fire stays amber: hue 14 to 55, saturation 0.30 to 0.72 (a long ramp, so a face beside a flame has no hard amber and slate patches), value 0.16 to 0.40; bright pixels such as lit windows need less saturation (0.20 to 0.42 from value 0.62 to 0.80, so a lit cheek does not wash out to slate either).
- Evening and morning light carries no colour: dusk and dawn keys are neutral, lamps, windows and the lantern are the only amber. By day wet ground, ruts and puddle props lose their gloss, so the pale sky does not turn them white.
- What the day shows of people (2.1, VIS-29) is in `master_skin` (`people_day`), not in the table, which cannot tell skin from timber: the shader paints the albedo of the living far warmer than meant to be seen, which the grade's own fire ramp takes most of back. `<id>_mask.png` (baked by `tools/forge/cloth_mask.py`) says where skin, leather and cloth are and carries the tone steps and the weave; the numbers are in `content_src/materials/skin_materials.json`. A body forged again must be baked again.
- By day bare skin of head and hands is lifted (linear x1.7, `master_skin`, not the table: timber and mud share the hue; on the living `people_day` lifts it again, by `day_skin_gain` up to the soft ceiling `day_skin_top`) and lamps cast a paler light on every figure but the player's arms; nothing changes at night. Blood soaked into cloth is a dark red leaning to maroon at night and on skin, and by day on cloth the blades' red (held under the cloth it fell below the grade's red window and came out black), never brown.
- Day rain: wet ground keeps 0.75 of its albedo (night 0.5), puddles mirror a dim sky (brighter on the square's cobbles, so the water reads among the wet stones), mud-puddle props have no sheen.
- **Mud is the normal ground** (MOOD-6; `shaders/master_world.gdshader`, `mud_*`, `mire_*`, `cart_*`, `inn_yard`, `inc/road_map.gdshaderinc`): the square's cobbles are under mud and show only round the well and the cross, elsewhere a few whole stones press through, dull, in ragged groups (mud stops at the joints: `cobble_stones.png`, one entry per stone of the cobble texture, baked by `content_src/world/stone_map.py`), and this layout holds at night too; roads and lanes are mud across the whole road as the game draws it (by day `road_mud.png`, the turf's own road, which also closes the track from the gate past the crossroads to the forest road; by night the control map `ground_ctl`) and carts have cut ruts across the square. A road outside the square is by night what it was before the mud (the approved nights are judged on it), except that in rain its wheel tracks hold new water at night too, and that on every road, in the square and outside it, the wet ruts' night sheen lies in ragged patches, not one smooth band (P3-96), which darkens the road a little. By day it is one even dark mud: its form comes from relief (normals only, no geometry), from the ridges beside the ruts and from water, never from blotches or colour: only blood reads red. Roads keep the narrow width of the approved meadow, and the mud follows it. By day the road into the square fades into the square's mud over its last metres and its two wheel tracks run on into it: a road's mud must never end in a front (`road_way_end`, `road_way_run`). A cobbled yard lies before the inn, with a fringe of mud where it meets the grass; its rule (mud or stone by the whole stone, judged at the stone's centre) holds at night too, and far off it fades to the smooth field.
- **Day shine** (P3-84): wet mud and unpaved earth have a least roughness by day (`mire_day_rough`), more where the normals turn faster than the pixels: a broad shine, no white sparks.
- **Crossroads wheel tracks** (`src/world/crossroads_ruts.gd`): they wander, swell, thin and are trodden away, by day hold water in places and are never black in rain; by night they also break off, mud creeps over the strip between them, and the wet ruts' sheen (`night_sheen_*` in `master_world.gdshader`) lies in ragged patches, not one smooth band; no ruled lines.
- **Standing water** in the mud lies in few, wide pools, level, with a ragged shore (hard by night, a soft wet edge by day) and a thin wet line round it, by night a stone breaking it here and there; by day no round rain puddle lies on paving or mud: the rain stands in the paving's joints and in these pools; on roads and lanes it lies as two narrow broken lines in the wheel tracks with a crown of mud between. It mirrors the pale sky by view angle (dark at your feet, a pale patch further off), with dark shapes where something would stand in it; pale, never chalk white. It stays on a dry day, widens in rain, and mostly fades on a dry night, when the approved night brightness stays. The water mirrors the sky as bright as it is seen (`g_sky_water`), so it dims at dawn and dusk; a road's wheel ruts by day run along its line, broken and ragged.
- **Rain** by night is the approved one (short upright streaks, a third as many, whole rings); by day it is many fine slanted streaks at every depth, seen against sky and dark roofs, never thinner than about a pixel and a half on screen (far ones fade instead of thinning into dots). **Drizzle** (`content/rules/weather_tuning.tres`): the overcast day's light (by day the ambient a touch higher, at night the overcast night's), ground wet to 0.7, finer, shorter and slower drops, denser than a thinned rain, soft rain sound.
- **Vegetation carries a slight touch of green by day** (VIS-27, `LeafGreen`, `content/light/leaf_green_tuning.tres`): spruces, their far billboards and the far forest near the camera, bushes, ferns, weeds, ivy, moss (on screen about hue 135 to 155, saturation 0.15 to 0.18) and grass (0.12 to 0.16); never above 0.20 on average, brightness as before. It is painted into the vegetation's own shaders and materials, not into the grade. Far hills, sky, ground, road, houses, stone, timber, cloth, people, animals and weapons take none of it, nor do dead trees. In rain the light and the wet leaves already mute it, so nothing more is taken off; a little less at dusk; none at night (19:15 to 05:30), by moon or by lantern. The shaded side of the near spruces is green too and not grey (VIS-31): their needles give out a very little green by day and their albedo beneath is lower to match, so a sunlit crown looks as before; the glow is gone by 18:00, and it dims with the rain, the fog and the storm as the light does.
- **The hides in the square are the only strong red in the square** (MOOD-8, `mat_hide`): raw skins on X-shaped frames beside the stalls, two at Shadow 0 and one more per Shadow level, at most seven (a new run starts at Shadow 1: three hang; all seven from Shadow 5 on). Clearly red by day from 15 m, but darker than fresh blood on a blade. The texture has the hue of blood (about 0, little green) at a saturation of about 0.7: the blood mask (0.36 to 0.54) keeps that even under the sheen of the sky; the mask is not widened. Under a lamp the hide takes less of the light and little of its amber (`lamp_neutral`, `lamp_share`), or it turns to orange leather, and it does not pale with the world from Shadow 4 on: `raw_hide.gdshader`, a small shader of its own, so that no other surface pays for it. The strength of the red is `value_gain` 0.68, the dark blood red the owner chose. Flesh side out and uneven: deep dark meat, pale fat and sinew, vessels, ribs, dark hollows where the blood has set, a dark dried rim, large wet patches, no fine grain. They read as skin, never as paint, cloth or a flag. Nothing else in the square may be red.
- The table sees colour only: any red or amber thing that saturated keeps its colour. Paint other things under those limits (hides must be red enough; thatch and straw dull enough).
- Film texture (`FilmPass`, setting **Film grain**: Off, Fine, Strong; Strong by default. Sliders make it Custom: grain strength 0 to 200% of Strong, grain size 1 to 3 px at 1080 lines, dark corners and soft edges 0 to 100% of Strong; the numbers below are Strong): grey grain 0.030 changing 24 times a second, corners 50% darker from 35% out, edges 2 px soft at 720 lines, a wide glow round flames, lit windows and floors hot with firelight 1.8 (Fine 0.3; firelight is told by its colour, grey light gives a fifth of it, blood none, walls and faces lit by a fire hardly any, or the room turns bright and smooth; added after the grade, so that it is not red at night). Ire's red edge replaces the dark corners. Under the interface.
- Motion blur (`MotionBlur`, setting **Motion blur**, on by default, never on Graphics Low): a film camera's 180 degree shutter at 24 pictures a second (1/48 s), the same at any frame rate. Only fast turns and fast things smear, the outline of a fast thing over what is behind it too: a smear under 0.4% of the width stays sharp (calm walking and looking), none is longer than 2%. Under the grain, the dark corners and the interface, which stay sharp; not over the Dream, not while paused, not across a cut.
- Gamma and contrast (`DisplayAdjust`, **Settings > Gamma and contrast**; 1.00 and 100% by default, which leaves the picture as graded): gamma 0.60 to 1.80 as a power curve, contrast 60 to 150% as an S-curve round mid grey, so black stays black and white stays white. Over the whole 3D picture, the Dream included, under the film grain and the interface. The page shows a night scene, a day scene (`assets/ui/preview/`, taken from the game without film texture) and black to white in eight steps, all changing with the sliders.

**One flame per room** (MOOD-3; `content/light/room_flames.tres`, `RoomFlames`). At night one main flame lights each lived-in room, the hearth where there is one: the inn's taproom (hearth), its rented room (the candle by the bed) and the church (the altar candles). The other lamps sink to a faint point, ceilings and corners go black, and the flame dances (`FlameMotion`, section 10) while the shadowless fills stay shallow. Only the light changes (energy, and at the inn hearth a warmer colour, which keeps dull cloth from reading red): a lamp keeps its place and range and still counts for the rules that read lamps. At the inn hearth the strong lamp lights neither the fireplace (firebox, surround, mantel, chimney breast) nor the taproom ceiling: the fireplace keeps the hearth's day light from a shadowless fill that no rule reads, so the stone round the fire stays visible and never outshines the flames, and the ceiling goes black (`InnDressing`, `RoomFlames`). By day the hearth lights everything itself and flickers as its own fire does. The fireplace and the taproom ceiling are meshes of their own, split off by `tools/world/build_inn.gd`; the hearth's shadow let light up through the thin upper floor, so the rented room's walls, floor, doors, props and dressing lie on a render layer the hearth lamp leaves out (`RoomFlames.ROOM_LAYER`); stairwell, loft and corridor do not.

**One window by day** (MOOD-12, in the inn's rented room; `content/light/day_window.tres`, `DayWindow`). One small window lights the room from the side: broad, soft grey light over the wall opposite and over whoever stands there, a much weaker floor, black corners, and a faint shaft with dust. The two other windows are boarded from inside, so the house looks the same from outside. The room's own surfaces keep a small share of the sky's ambient light (`ambient_share` in `master_world`), and a shadowless spot lights only them and the people in the room (a render layer of its own): no probe, no global light in real time, no new shadow map. It follows the sky (hour and weather; fog, rain and storm are duller). From 18:00 to 19:00 the room goes over to its night lamps. By day the room's two night lamps are only a faint point, and the door lies outside the window's light: a weak grey shadowless fill at the door (`DoorFill`) keeps its outline findable from inside.

**More rooms** (P3-105; `content/light/day_room_*.tres`, one file per room). The inn's loft: the west window is open, the two south ones are boarded from inside, the same broad cold light, and at its open doorway the ambient light stays whole and sinks into the room over 1.8 m, so the corridor sees no edge. The loft, larger than the rented room, keeps more of the ambient light (`dim` 0.7) and has a wider cone aimed lower, so that in a storm its walls can just be made out. The inn's corridor is softer (more ambient light kept, a weaker light from its east window, no boards); where it meets the loft both keep the same ambient light. The rented room's window is lit all day; the loft's and the corridor's only while the eye is upstairs or at the foot of the stair, coming softly. The church nave has no such light yet (P3-114).

**Inside colours** (MOOD-16; `content/light/inside_colours.tres`, `MoodGrade.grade_inside`, `InsideColours`). Inside a building the grade has its own day and night tables; outside is unchanged. By day the window's light stays cold and pale (hue about 205) and the grade lays only a weak cold tint under things: shadows cool (hue about 150 to 165, saturation about 0.2), middle tones nearly neutral, and things keep most of their own muted colour. Warm colours by day (straw, wood, skin, what a fire reaches) are held at hue 26 to 35 with saturation 0.55 at most, so no fire-lit surface reads red; fire's own light (a fire colour still saturated past about 0.6 after the outside grade: coals on a wall and floor, a hearth and its flames), a flame (warm, saturated and very bright) and blood (hues under the ramp at 10 to 15) are left as they are. (The first day colours, with stronger green over the things' own, read much too green.) By night all the flame reaches is amber (hue 27 to 35, saturation 0.5 to 0.75); shadows tend toward blue (hue 215, saturation up to 0.28, at the same brightness: wholly below a picture value of 0.04, gone at 0.42, through grey in between), but not blood, cold light or the deep orange glow beside coals and flames (input saturation from about 0.7); fire's own light (the glow behind the flames, their tips, what a hearth colours deep orange) keeps the saturation and hue it has outdoors; cold moonlight stays cold only where it is bright. Blood is graded as outside and stays the strongest red. The brightness is the outside grade's (night 2 % under). The weight comes from the camera's depth behind the walls of an `InsideVolume` (one per building, set by the builders), eased over 0.5 s; no rule reads it. Indoors the weight is whole everywhere; the ramp is the doorway's own 0.3 m. The view out of a window takes the indoor rules. The fully indoor tables have 64 entries a side (`table_size` in `inside_colours.tres`), all other tables 40: at 40 the green of dim candle-lit plaster fell between the first entry (pure red, kept as blood) and the next, and the read took 60 % red, so the plaster showed blood red with a hard edge (MOOD-18). The door's blends stay at 40. The outdoor table has the same coarse spot and is left as approved.

**Clear windows** (GLASS-1; `scenes/world/buildings/window_glass.gdshader`, `content/light/house_rooms.tres`, `HouseRooms`, `HouseRoom`). Every window of the village without closed shutters is real glass: thin, smeared with old dirt that is thickest at the edges, a weak mirror of the sky at a slant, and a room behind it. Within 8 m one sees in; from there to 18 m the pane turns back into the dark or amber pane it always was, so the village seen from afar, and the village that hangs over the Dream, keep their look. Behind each window stands one poor room: a bed with a straw tick, a table with a candle, a chest, crocks on a shelf, a hearth where the house has a chimney; book and bread for priest and baker. By day a weak grey light from the sky lets one make the room out, never bright; once the windows are lit the candle or the hearth burns, and it is the only colour. The furniture keeps the way in from the door free (`tools/world/export_places.gd` refuses a blocked doorway). The rooms of the village's 18 homes (P3-169) are lit like the taproom: the light their walls and floor throw back is baked (`content/light/bounce_home_*.tres`), so by day it falls in through the windows and sinks into the corners. At night the candle or the hearth casts real shadows, and only the things of the room cast them. Bed, table, bench, chest, shelf, hearth and the joists under each floor are hand-made and worn (`tools/forge/props/room.py`): no straight edge, no two boards alike.

**Old houses** (MOOD-7; `shaders/inc/house_age.gdshaderinc`, the `age_*` values of the wall, timber and roof materials). Every village house is stained: dark runs under the eaves with washed plaster between them, patches where the coat fell, a ragged foot of damp and moss, soot licking out over windows, doors and chimney mouths. Age is contrast, not a darker wall: walls in shade are already near black by day. At night the walls under thatch keep their stains and are lifted a little (`AGE_NIGHT_LIFT`); by day stone and timber in the shade of the eaves get light back in the washed parts only (`age_day_lift`). Tiled roofs carry rain lanes, moss, leaf dirt at the foot and single slipped or missing tiles. The inn, one long front seen from the road, needs bolder marks: paler plaster with fewer streaks and one bare patch of wattle between the upper windows, a roof with washed pale slates between wide dull lanes, and an eave whose zigzag is broken by missing, slipped and loose tiles (`tools/world/worn_tiles.gd`). Iron on the houses is rusted black by day. Rooms do not age: the inn's and the open smithy's are left out. Rain runs are single streaks, each with its own start, width and length; they begin anew at every storey and never cross from plaster to timber. By day the sky fills the shade a little, so that stone, plaster and timber can be told apart; at night nothing is added. The better houses (inn, baker, smithy, rectory, priest's house) wear worn plaster (`mat_plaster_worn`, `mat_inn_plaster`; `age_worn`): by day about a tenth darker on the whole, through marks and not through an even coat of dirt. The plaster between them stays pale; a few wide ragged streaks of uneven length hang from the eaves, the gable's cross beam and the sills, damp climbs to about 0.8 m, and here and there the coat has come off and the wattle shows. One must see at a glance, at 10 to 15 m, that the house is old. Their beams and shutters (`mat_timber_worn`, `mat_planks_worn`) get no light back by day: they stay near black and stand out from it. At night none of this wear shows and the plaster is as bright as before.

**Forged walls** (`tools/forge/houses`; approved 2026-12-27). Rubble whose stones stand out in real relief after a photographed wall, dressed stones at corners and openings, crooked hewn beams with uneven plaster between them that has fallen from its laths here and there, board doors and shutters on iron straps. No lattice doors, no straight clean edges, and no light through doors or closed shutters. Baker, smith, rectory and priest's house are better kept than the poor houses: roofs of split shingles, gables of boards or timber, masonry under old lime plaster on the last two. The church's nave is stone up to the ridge, with a small round window in each gable, buttresses and a shingle roof. Stones modelled smooth look like toys by lantern light: the relief must come from a real wall.

**Bounced light in rooms** (approved 2026-12-27, at half the worked-out strength). Walls, ceiling and people near a fire catch a little of its light back; the far corners sink deeper into the dark than without it. A room must never look evenly lit.

**Sky light outdoors** (P3-174, approved 29 December). Under a grey sky, places that see little of it are darker: below eaves, stalls and the well's roof, in the alleys, at the foot of walls and things. That contact is what makes a thing stand on the ground instead of floating on it. Open ground, roofs and the sky keep their brightness.

**Thatch** (MOOD-7; `thatch_roof_*`, `mat_thatch`). Hipped, blunt at the ridge, hanging over the wall heads, with an eave that wanders and frays, lumps and one slid patch: never a clean edge, a sharp peak or a smooth cone. Straw lies straight down each slope, its cut ends show as a stippled band under the eave. On two storeys the ridge is longer and the straw droops at the corners only, beside the lit windows. A chimney comes out through the straw near the ridge, with a rolled collar and soot round it. A door lantern hangs from a board on the wall, wholly below the straw; creepers grow on the wall, not where a gable used to be. Nine pieces serve fifteen houses, turned and mirrored; tone, rain lanes and moss come from the house's place on the map, so no two match. Straw is grey-brown and darker than the sky behind it. `poi_house_2` and rows 1, 3 and 5 keep two storeys: their lit upper windows belong to the night picture. By day the straws show one by one, bleached grey with pale worn streaks and faint green-grey moss; from 10 to 34 m on a roof slowly turns paler toward its eave, too slowly to see while walking: across the square it stands dark against the forest, with a pale lower edge; from 9 to 20 m on its courses give way to long straws down the slope, or it would look woven. The dark of the upper slope runs out ragged into the paler straw below, the loose wisps under the eave are as dark as the straw behind them, and nothing ends in a hard edge at a hip. At night straw is no brighter than the tiles it replaced.

**Darkness is gameplay.** Unlit ground at night reads at 2–4% display luminance, lantern radius is 9 m, torch radius 7 m with flicker. Use the AgX tonemapper.

## 3. The master material

One shader family, `res://shaders/master_world.gdshader`, covers every world surface. `master_skin.gdshader` covers characters and creatures. Both include `res://shaders/inc/woodcut.gdshaderinc`. No other opaque surface shader is allowed, except the special-purpose ones listed in architecture.md §11.

| Uniform group | Contents |
|---|---|
| Base | albedo, normal, ORM textures (or flat colour plus triplanar set), `tint`, `saturation` (default 0.55), `value_gain` |
| Triplanar | `use_triplanar`, metres per tile, blend sharpness. For flat-coloured packs with no textures. **World space for fixed things, object space for anything that moves** (weapons, doors, animals), or the texture slides over it |
| Terrain | `splat_map` and 4 texture sets (mud, forest floor, rock, cobble), height-blended |
| Woodcut | `hatch_strength` 0.30, `hatch_scale`, `ink_crevice` 0.25, `ink_fade_start` 6 m, `ink_fade_end` 18 m |
| Wetness | global `g_wetness` 0–1, per-material `porosity`: darkens albedo, lowers roughness, flattens normals, puddles in low-slope areas |
| Grime | world-height mud line, soot mask |
| Blood (skin shader) | instance uniforms `blood_amount`, `blood_dry`, mask in UV2.y |
| Dismemberment (skin shader) | instance uniforms `severed_mask`, `keep_only`; segment id in UV2.x (architecture.md §6.4) |

- **Hatching** is computed in shadow: a tiled stroke texture (`tex_hatch`, drawn by `paint_textures.py`), oriented along the surface, shown where direct light is below 0.35, never on faces that are fully lit.
- **Texture filtering** is linear with anisotropy; this is not a pixel-art game.
- Global shader parameters (`g_wetness`, `g_shadow_level`, `g_time_of_day`, `g_sky_water`, `g_wind`) are written only by `WorldEnvironmentController`.

## 4. Where assets come from

Four routes are allowed (human, 2026-12-17). Try them in this order ◆, because each step costs more time, money or legal care than the one before. The order is about where the raw material comes from; the result meets §1.1 on every route, so a library model as it came is rarely the answer for anything the player sees up close:

| # | Route | Good for | Details |
|---|---|---|---|
| 1 | **Asset library**, as raw material | Building grids, collision, clips, tiling materials | §4.1–§4.3 |
| 2 | **Blender**: a forge script, or by hand through the Blender MCP | People, animals, things, houses, plants: whatever is seen (script); one-off pieces (MCP) | §1.1, §4.4 |
| 3 | **Free from the web: CC0, or CC BY when clearly better** (Sketchfab above all for models) | Sounds, textures, models | §4.5 |
| 4 | **Tripo3D from a picture**, then Blender | Organic one-offs the library lacks: monsters, animals, carved and broken things | §4.6 |

Whatever the route, the result has the same film quality (§1.1), the same master material, the same skeleton and the same taste gates. A player must not be able to tell which route a thing came by.

### 4.0 The library

Private repository: `https://github.com/khuzul2/assets_for_games`. Over 41,600 assets in 335 packs, checked in `index/packs.json`. All are CC0 except the few CC BY packs, which `find_assets.py` marks `credit required` (licence in `licenses/<pack>.txt`, credit line in `packs.json`). Both kinds may live in the public game repository; a CC BY asset needs its credit line in `CREDITS.md` and the game's credits. Credit the CC0 authors in the game anyway.

**Every new model goes into the library first** (the human's rule, 2026-12-21), whatever route it came by: renamed by the library's naming rule, a self-contained `.glb`, a preview, a pack entry and a licence file (library `README.md`, Add assets). The game then copies it from there like any library asset.

### 4.1 Getting library assets

Fetching was tested on this machine: 4 seconds for the index, 2 seconds per pack. Run it **in PowerShell**:

```powershell
git clone --filter=blob:none --no-checkout --depth 1 https://github.com/khuzul2/assets_for_games C:\dev\_assets_for_games
```
```powershell
cd C:\dev\_assets_for_games; git sparse-checkout set --no-cone '/*.md' '/index/' '/tools/' '/licenses/'; git checkout
```
```powershell
python tools/find_assets.py "barrel" --pack quaternius-fantasy-props-megakit
```

- **In Git Bash, run `export MSYS_NO_PATHCONV=1` first.** Otherwise `/index/` silently becomes `C:/Program Files/Git/index/` and the index and tools never appear.
- **Never run `git ls-tree -l` or anything else that asks for blob sizes** in this clone: it downloads all 40,000 files one at a time.
- Search with `find_assets.py`. Do not load `index/*.jsonl` into context: together they are 17 MB.
- Look at the preview sheet before choosing. Fetch it with `git sparse-checkout add '/previews/models/<sheet>.jpg'`.
- Fetch the files you need, not whole packs: the pack that holds the pitchfork is 61 MB. Only the village, ruins, props and nature kits are fetched complete.
- The index is the truth. If a name is not in it, the asset does not exist. Do not guess names.

### 4.2 Allowed library packs

The library mixes many styles. Use only these packs; anything else needs an entry in this table first.

| Pack | Used for | Surfaces | Treatment |
|---|---|---|---|
| `quaternius-medieval-village-megakit` (176) | All village buildings | Textured PBR trim sheets | Master shader, desaturate, darken |
| `quaternius-fantasy-props-megakit` (94) | Interiors, props | Textured PBR trim sheets | Same |
| `quaternius-stylized-nature-megakit` (68) | Rocks, bushes, living broad-leaved trees, mushrooms | Textured | Same. The firs, ferns, weeds and bushes (P3-157) are our own, from Poly Haven plants (below), the bare trees and the village's pollards grown by our own tool (P3-155, P3-159), and so is the ivy on the village's walls (P3-156) |
| `quaternius-modular-ruins` (91) | Church, manor, crypts, bear traps | Flat colour | Triplanar stone and wood |
| `quaternius-universal-base-characters` (10) | Every human and humanoid body, hair, beards | Textured | Forge (§5) |
| `quaternius-universal-animation-library`, `-2` (43 clips each) | All humanoid animation | – | Use the file `mannequin-animations`, **not** `mannequin-animations-root-motion`, which has the same clip names. Imported once, shared |
| `quaternius-animated-animals` (12) | Wolf, dog, deer, stag, cow; seeds for bear, goat, cat | Flat colour | Forge (§6) |
| `quaternius-medieval-weapons` (24) | Falchion, war hammer, longsword, heater; the weapons the player holds are our own (§8) | Flat colour | Triplanar metal and wood, scale |
| `quaternius-medieval-village` (44) | `bell`, `well`, `market-stand-1`, `market-stand-2` only | Flat colour | Its whole buildings are miniatures: do not use |
| `kenney-graveyard-kit` (91) | Altar, hay bales, cross, coffins, gravestones, iron fence, crypt shells, hand lantern | Palette texture | Replace material, scale |
| `kaykit-fantasy-weapons`, `kaykit-adventurers` | Halberd; quiver | Palette texture | Replace material |
| `quaternius-medieval-dungeon` | `bones` and similar crypt dressing | Flat colour | Triplanar |
| `kaykit-resource-bits`, `kaykit-restaurant` | Small food and ore items | Palette texture | Replace material |
| `kaykit-mixed-bag-2` | `ornate-mirror` only | Palette texture | Replace material, scale |
| `polyhaven`, `ambientcg` **materials** | Source for terrain and triplanar sets | Photo scans | **Must pass the paint filter (§4.3)** |

**Allowed 2D packs:** `kenney-splat-pack`, `kenney-particle-pack`, `kenney-smoke-particles`, `kenney-input-prompts`.
**Allowed sound packs:** `auldhame`, `owlishmedia-sound-effects`, `artisticdude-rpg-sound-pack`, `rubberduck-80-rpg-sfx`, `rubberduck-100-sfx-2`, `wyzowl-sfx-kit`, `kenney-rpg-audio`, `kenney-foley-sounds`, `kenney-impact-sounds`, `pixelboy-western-fps-2d`.

**Banned:** `quaternius-ultimate-monsters`, `-cute-monsters` and all `kenney-mini-*`, `-cube-*`, `-blocky-*`, `kaykit-*` characters (toy proportions); `quaternius-modular-men` and `-women` (modern clothes, different skeleton); Poly Haven **models** as they are (20,000 to millions of triangles of photo scan). They may be the source of light models of our own, approved from pictures in the game: so far the firs (`pine-1…5`, two saplings) and the forest ferns and the leaves of four weeds (human, 2026-12-27) and the leaves of the bushes (P3-157; human, 2026-12-28); the **pictures** in `pixelboy-*` and other pixel-art packs; all `music/` (41 tracks from one pixel-art RPG pack. Nobody here has heard them; the GDD asks for silence and Shadow drones instead).

### 4.3 The paint filter ◆

**For the library's tiling materials only.** Models of film quality do not go through it (loosened by the human, 2026-12-27): their surfaces come from CC0 scans and keep their fine edges, and are darkened, dirtied and pulled to the palette by their own forge. The GDD forbids photo noise on low-poly meshes, and every tiling material in the library is a photo scan, so `tools/forge/paint_textures.py` converts those: an edge-preserving Kuwahara filter on albedo, posterised to about 24 values with palette pull; normals low-passed and then sharpened along strong edges; **roughness left untouched**, as the GDD requires. Needles, fronds and leaves taken from Poly Haven plants (`tex_fir_boughs`, `tex_fern`, `tex_weeds`, `tex_bushes`) do not go through it: under the grade they need their fine edges (human, 2026-12-27). The bark of the bare trees (`tex_bark_old`) takes the lightest pass, and its moss is drawn to grey brown. Forged textures are stored as lossless `.webp` where that saves enough: after a forge run, `python tools/import/lossless_webp.py --apply`.

**Ivy on the walls** (P3-156): old, half bare and grim, never a cottage garden. A few gnarled stems come out of the ground at the foot of the wall and carry leaves only from knee height or higher; two of the fourteen plants are nearly dead. Each is grown on the stones of its own house (`content_src/world/ivy.json`, `tools/forge/build_ivy.py`), keeps clear of panes, shutters, doors and lamps, and is made anew when that house's walls change. None grows on the church's painted wall. No free library has scanned ivy, so its leaves are drawn (`tools/forge/ivy_leaves.py`) with the veins, tears and brown rims of real ones. They hold still in the wind: a moving plant that casts shadows makes every lamp near it draw its shadows anew in each frame.

| Output set | Source materials |
|---|---|
| `tex_mud`, `tex_mud_leaves` | `brown-mud-dry`, `brown-mud-leaves-01` |
| `tex_ground_mud` (the terrain's mud; `tools/forge/ground/mud.py`, not the paint filter) | Poly Haven `brown_mud_03`, `brown_mud_02`, `brown_mud_rocks_01`, `forest_ground_04` |
| `tex_ground_woods` (the terrain's floor under the trees; `tools/forge/ground/woods.py`, not the paint filter) | Poly Haven `forest_leaves_04`, `forrest_ground_03`, `forrest_ground_01`, `dry_decay_leaves` |
| `tex_forest_rock` (boulders and the small stone of the woods; `tools/forge/forest/rocks.py`, not the paint filter) | Poly Haven models `rock_moss_set_01`, `rock_moss_set_02` |
| `tex_sky_clouds` (the cloud cover by day; `tools/forge/sky/clouds.py`, not the paint filter) | Poly Haven sky `overcast_soil_puresky` |
| `tex_sky_moon` (the moon's face; `tools/forge/sky/moon.py`, not the paint filter) | NASA/GSFC/Arizona State University, LROC WAC mosaic of the near side, public domain |
| `tex_forest_wood` (fallen trunks, stump, dead branches; `tools/forge/forest/wood.py`, not the paint filter) | Poly Haven models `dead_tree_trunk`, `dead_tree_trunk_02`, `tree_stump_01`, `dry_branches_medium_01` |
| `tex_forest_floor`, `tex_needles` | `forrest-ground-01`, `forest-ground-04`, `forest-leaves-02` |
| `tex_cobble`, `tex_cobble_moss` | `cobblestone-floor-08`, `mossy-cobblestone` |
| `tex_rock`, `tex_rock_moss` | `rocky-terrain-02`, `aerial-rocks-02`, `mossy-rock` |
| `tex_church_stone`, `tex_ruin_stone` | `medieval-blocks-03`, `castle-wall-slates` |
| `tex_timber`, `tex_planks` | `rough-wood`, `weathered-brown-planks` |
| `tex_iron`, `tex_rust` | `ambientcg` `metal-032`, `rusty-metal-02` |
| `tex_snow` | `snow-02`, upper slopes only |
| `tex_cloth` | `ambientcg` `fabric-030` |
| `tex_hatch` | None: drawn by the script, 4 densities in one texture |

### 4.4 Blender, by script or by MCP

- **Script first.** A forge script with a recipe can be run again, reviewed and improved. Use it for everything that comes in more than one version: people, animals, kits, weapon scales.
- **The Blender MCP** is for single pieces that need eyes and hands: sculpting a relic, repairing a Tripo mesh, posing, fitting a garment, keying a special animation.
- Handwork cannot be repeated by a machine, so it must not get lost: commit the working file to `content_src/models/<asset>.blend` next to the exported `.glb`.
- Setup and safety rules: architecture.md §13.2.

### 4.5 Free assets from the web

- **Prefer the library**, then CC0 or public domain from the web. **CC BY (4.0 or 3.0) is allowed when it is clearly better** than what the library or a forge script gives (the human's rule, 2026-12-21; the first was the first-person arms). Never NC, ND or SA, never "free", "royalty-free" or a site's own "standard" licence. The two OFL fonts in §12 stay allowed.
- **One exception, the human's (2026-12-24): the CMU Graphics Lab Motion Capture Database** (mocap.cs.cmu.edu), which is neither CC0 nor CC BY, may be used for recorded movement. Its acknowledgement goes word for word into `CREDITS.md` and the game's credits. It covers this database only; no other source with its own terms.
- A CC BY asset ships with its credit line (title, author, link, licence, link to the licence, "modified") in `CREDITS.md`, which the build copies next to the game, and in the game's credits.
- **Sketchfab** is the first place to look for models: `python tools/sketchfab.py search` in the library repo lists only CC0 and CC BY models, with faces, clips and likes, and needs no login. `download` uses the human's API token from the `SKETCHFAB_API_TOKEN` environment variable. Until that token is set, an agent asks the human to download the model and gives the link. Either way, name the model, its author, licence and size to the human before it is downloaded.
- Open the asset's **own page** and read the licence there. Packs and search pages mix licences. If the page is unclear, or the uploader plainly does not own the thing (film, game or TV sounds), leave it.
- Record page address, author, exact licence wording and date in the manifest.
- **Respect the site.** Apart from the Sketchfab API above, where a download needs an account, or the site's robots file closes it to robots, the human downloads. Agents only read pages there and add the file to the list for the human. They create no accounts and look for no way around.
- Works of the US government are public domain in the USA and allowed here. Credit them, with the line "No claim to original U.S. Government works".
- Nothing cloned: do not feed recorded voices to a voice generator. Several authors forbid it.

### 4.6 Tripo3D

Tripo turns one picture, or several views, into a textured mesh. Facts read in its terms and documentation on 2026-12-17, route and prices updated 2026-12-18:

| Topic | Fact | Rule here |
|---|---|---|
| Licence | On free use, "Tripo retains all rights". Paid users get all rights to inputs and outputs, including distributing and licensing them | **Paid account only.** One free result in the game would be a legal hole |
| Uniqueness | No guarantee that others do not get a similar model | Fine for props. Miclet must be reworked by hand anyway |
| Route | Since 2026-12-18 through Tripo Studio MCP (AR §13.2), on the human's Studio credits. The developer-platform API (`tripo-cli`) has its own wallet and is unfunded | Studio MCP only, unless the human funds the API |
| Price | Studio credits, the same per task as on the web, but **each step is billed on its own**. Example from Tripo's help page (*How Do Credits Work with Tripo Studio MCP?*, read 2026-12-18): an Ultra model with texture is 40 credits, as Single Image to Model 15 + Refine model 15 + Texture Generation 10. Free trials and free retries do not apply: a retry is a new job at full price | Budget below, counted in Studio credits. One step at a time, and look before paying for the next |
| Size of mesh | Two routes: HD (surface detail) or Smart Mesh (clean structure for a DCC tool or engine); a separate low-poly step exists | Smart Mesh for anything that moves or will be reworked. Never the low-poly step for what the player sees up close (§1.1) |
| Light in the texture | Baked-in light must not survive | Ask for unlit, even albedo; fix in Blender if it comes back lit. Our light moves |
| Rig | Biped with Unreal-style bone names, quadruped, bird and more | See below |
| Results | Not in the Studio web library: only the agent that made them can fetch them. Download links expire within minutes | Export and download at once into `content_src/`, and record the task ID |

**What a Tripo mesh still needs, in Blender:** real size in metres, origin, clean topology, and the detail and surfaces of §1.1 from our own forge, because raw results look like glossy photo scans. Nothing goes from Tripo straight into the game.

**Skeletons.** Humanoids are bound to our 65 bones (§5.2), never to Tripo's own rig. Quadrupeds are fitted to the skeleton of `quaternius-animated-animals`, so that its clips keep working. Only a creature that fits neither may keep a Tripo rig.

**Pictures to start from:** our own renders and sketches, pictures made with Tripo's own image tool on the same paid account, public-domain art such as old woodcuts, or pictures the human supplies. Never photos of real people, other games' art, or web pictures without a checked licence.

**Where it is worth trying** ◆: Baron Miclet, the plague abominations, the demon, bear, goat and hen, relic, pillory, mandrake, church statues, individual faces for the key cast. **Where it is not:** walls, floors and roofs that must snap to the grid, weapons already in §8, whole dressed villagers.

**Money** ◆: the human signs in, pays and names a budget. Until then this route is closed and everything has a fallback by routes 1–3. The budget is counted in Studio credits. For scale, at the 40-credit example above: 25 assets with 3 tries each cost about 3,000 credits, before rigging or extra steps.

## 5. Humans

Everybody new is made by `tools/forge/people` at film quality (§1.1, §5.3). Faces may come from any route in §4 if they fit the head of the skeleton and move like the others'.

### 5.1 What was proven

*The first test, kept for what it taught about skeleton and cuts. Its triangle count is no target any more (§1.1).* A prototype built on 2026-12-17 turned `superhero-male-full-body` into a clothed peasant with a Blender 5.3 script:

- Tunic, hose and boots made by copying and offsetting body faces. Body, tunic, hose and boots together: **3,699 triangles**. Eyes and eyebrows add 1,752 and must be reduced.
- No unweighted vertices. Imported into Godot 4.7, it played `Sword_Regular_A` from the animation library with no retargeting.
- Severing an arm and spawning it as a separate limb worked with one mesh and one shader parameter.

**What the prototype got wrong, and the real tool must fix:** the heroic muscles show through the cloth; toes show through the boots; jagged gaps at wrists and boot tops; a stray `Icosphere` mesh comes in with the import and must be deleted.

### 5.2 Skeleton contract

All bodies, hair and both animation libraries share the **same 65 bones in the same order** (`root, pelvis, spine_01…03, neck_01, Head, clavicle_l…`). This is the humanoid skeleton of the game. **No asset may add, remove, rename or reorder a bone.** Extra parts (tails, horns, second arms) hang from existing bones.

Rest poses differ between bodies and animation library: up to 23° at the neck and 8 cm at the shoulders. Played directly, hands land within 2–4 cm and feet within 8 cm of the original. Only the pelvis has a position track. Consequence: use clips as they are, and correct feet with foot IK and weapon grips with hand IK.

### 5.3 The people forge ◆

`tools/forge/people/make.py <id>`, driven by one recipe file per person (`tools/forge/people/recipes/<id>.json`); its README has every step and key. It gives each person what §1.1 asks for:

1. **Body** from the MakeHuman base mesh (CC0): age, height, build, stoop, hands and face of their own. One subtle wrong thing in the face, never a mask.
2. **Clothes** simulated as cloth on that body: wool, linen, leather, mail and plate with seams, folds, patches, mud and wear.
3. **Hair and beard** of cards drawn as single fine strands (`hair_strands.gdshaderinc`).
4. **Surfaces** at 4096 px for colour and 2048 px for relief: pores, dirt, veins, weave, rust. No file over 10 MB.
5. **Face shapes** for fear, pain, scream, blink and speech; eyes with a wet edge that look at things.
   - **Resting look:** no villager's face is blank. `content/rules/face_moves.tres` mixes five looks (stern, weary, grim, sour, haunted) from the same shapes, with shares below zero too: less than no blink opens the lids, less than no speech presses the lips together. `look_of` names the look of the main people, everybody else draws one that stays theirs; a child has 0.6 of it. It ebbs and swells, gives way to fear, pain, a scream and death, and leaves the lips to the words. Fear with the mouth drawn narrow looks like a smile: try a new look on several faces.
   - **Eyes** (`film_skin.gdshader`, made by `tools/forge/film/make_shaders.py`): a wide pupil (0.16 rad), a dark iris with a darker ring, the upper lid's shadow, one small glint of the nearest light. They take half of the lamps' light, or they turn as pale as the skin beside a fire. Milky eyes keep their paint. **Light eyes** (owner, 2026-12-30): a few people have a light blue iris instead (`eye_pale`), and two, the herbalist and the sacristan, one eye of each colour; `GazeTuning.light_eyes` names them, and `light_every` gives light eyes to one in six of those without a name. A body that wears two colours needs its left eye marked by `tools/forge/people/odd_eyes.py`.
   - **Hair and beard take 0.36 of the lamps' light and of its bounce** (`by_fire`), shine included: lit as skin is, they glowed orange by every fire.
6. **Movement shapes** for skirts and gowns (`SkirtBend`) and for cloaks, shawls and long hair (`cloth_sway`).
7. **Cuts:** thirteen dismemberment segments along fixed planes, through cloth and body together, with closed stump caps on both sides. Segment ids, wear mask and cap markers go to UV2 exactly as defined in architecture.md §6.4. **Blender's glTF export flips V (tested): write `1 − value` into the V channel.**
8. **Light body** `<id>_light.glb`, for the distance and for cutting.
9. **Hook-up and proof:** `hookup.py <id>`, `check.py`, `tests/unit/forge/test_film_bodies.gd` (at most 82,000 triangles, 16,000 for the light body), then pictures in the game: walking, sitting, kneeling, striking, by day and by lantern.

Children and infants come from the same forge. They are never cut: every face of theirs is in segment 0, without caps.

The first forge (`tools/forge/forge_humanoid.py`, recipes in `content_src/characters/`) made the bodies of up to 4,000 triangles. They remain as the contract for skeleton, segments and hit zones. **Nobody new is made with it.**

**Segments:** 0 torso, 1 head, 2 pelvis, 3 upper arm L, 4 lower arm L, 5 hand L, 6 upper arm R, 7 lower arm R, 8 hand R, 9 upper leg L, 10 lower leg L with foot, 11 upper leg R, 12 lower leg R with foot. Child recipes have every face in segment 0: no cuts and no caps.

### 5.4 Who wears what ◆

| Group | Build and clothes | Read at 20 m |
|---|---|---|
| Priest | Tall, gaunt, black cassock, white collar strip | Vertical black bar |
| Housekeeper | Headscarf, long grey skirt, key ring | Keys catch light |
| Innkeeper | Broad, rolled sleeves, stained apron | Wide, pale front |
| Herbalist | Old, stooped, layered shawls, pouch belt | Bent silhouette |
| Blacksmith | Thick arms, leather apron, bald | Triangle torso |
| Baker | Round, flour-pale, cap | Pale dust |
| Hunter | Lean, hood, quiver on back | Hood and quiver |
| Madman | Emaciated, rags, plague scars, barefoot | Twitching, thin |
| Inquisitor | Very tall, dark plate, white tabard with a black cross, wide hat | Hat brim |
| Watchmen | Padded gambeson, grey hood, staff and hand bell | Lantern at hip height |
| Men-at-arms | Mail, kettle helm, grey tabard, lantern | Round helm, light |
| Ambient (22) | 8 recipes × 3 colour and face variants; 4 child recipes | Mud browns |
| Baron Miclet | §6 | Too-long arms |

**Hair, linen and wool, as built** (`tools/forge/hair_forms.py`, laid over a recipe by its `dress` block):

- Hair and beards are matted clumps with ragged ends, never a smooth cap. Women wear a linen coif or wimple, men a wool hood with its own shoulder cape. Hats and helmets sit over the hair, and every crown is closed. Cloth is coarse, undyed homespun with dirt rubbed into the skin; only the watch and the well-fed wear even wool.
- Weights: beards, coifs and the locks beside a face hang on the `Head` bone (at least 0.9 for beards and locks), or a bent neck drags them across the eyes. All hair hangs on at least 0.85 `Head`, the rest on `neck_01`, never on the back, chest or shoulders: tips that follow the shoulders stand off like a spike when the head bows. Its ends lie close to the neck at uneven heights.
- Where a chip would show between coarse panels, what lies under hood, hair or linen is painted in its colour (`lined` in the recipe).

**Animation coverage.** The two files hold 85 different clips (`A_TPose` is in both). They cover walking, jogging, sprinting, crouching, sitting, talking, lantern and shield idles, sword chains, block, shield dash, throw, kick-like hooks, knockback, hits, one death, farming, chopping, carrying, lying to idle, and zombie movement. Godot renames them on import: **`Walk_Loop` becomes `Walk` and loops automatically.** Missing: kneeling in prayer, bow and crossbow, thrusting with a two-handed pole, cowering, sweeping, hammering at a forge, being pilloried. Make those with `tools/forge/pose_clips.py`, which keys poses on the 65-bone skeleton from `content_src/characters/poses/*.json`; use ragdolls for death variety.

### 5.5 First-person arms ◆

The player's hands are bare: a grown worker's hands with creases, veins, broken nails and ground-in dirt, in a coarse wool sleeve with a turned, stitched cuff and a grey linen shirt showing under it (`tools/forge/arms`). No gloves, no modern cut or seam. They sit on the skeleton of the earlier arms, so every authored grip and swing still fits. Each of the four traits has two visible stages on them. **The weapon leads and the arms follow:** each move is a curve of weapon positions and rotations stored in data (architecture.md §6.2), and two-bone IK places the hands on grip markers. This suits agents, because a swing is tuned by changing numbers and looking at a filmstrip, not by hand-animating.

### 5.6 Motion ◆

How everything that moves should move: the twelve principles of animation (Thomas and Johnston, *The Illusion of Life*), adapted to a real-time first-person game. Plan and research: the human's doc "Animation principles for Satan's Folks" (2026-12-20). **Control wins:** when a principle and responsiveness conflict, responsiveness wins for the player and readability wins for enemies. Numbers live in `content/moves/motion_rules.tres`; `python tools/gd.py check` enforces the ones marked ✓ (architecture.md §6.5). A reviewed exception is one line with a reason in `tools/validate/content_waivers.json`.

| Principle | Rule |
|---|---|
| Anticipation | **Player:** a light attack reaches its active window ≤ 250 ms after input, blend included ✓; a heavy ≤ 400 ms after its hold ✓. Anticipation lives in the heavy's hold (the weapon drawn back from the press), the guard pose and a pull-back inside the windup, never in a longer windup. **Enemies:** windup ≥ 0.5 s (ambush fodder ≥ 0.45 s) ✓, with a start cue or a tell ✓, and the weapon hand moving ≥ 25 cm during it ✓ |
| Slow in and slow out | Timing curves run from 0 to 1 and never go backwards; no flat stretch over 60 ms outside a tagged hold ✓. Player strikes leave the windup fast and ease into the recovery; enemies ease into the top of the windup (the readable hold) and strike fast. Every blend of a visible pose eases (spring or smoothstep), never linear |
| Timing | One source: `MoveDef` and `AttackDef` drive both the rules and the look. The weapon tip is fastest inside the active window ✓. Heavier weapons take longer; hit-stop, camera kick and recoil scale with damage |
| Arcs | A swing's tip path bows ≥ 15 % of its chord ✓. Thrusts (knife stab, pitchfork) are straight on purpose and tagged `thrust` |
| Follow-through and overlap | Recovery, recoil spring and sway lag carry the weight. Camera kick, weapon recoil and off hand peak 1–3 frames apart, not on one frame. Follow-through never locks control: any recovery cancels into block or dodge (game-design.md §8.1). Nothing is fully still: breathing stays on |
| Fluidity | No pops: every transition, sampled at 60 Hz, keeps weapon, hands and bones within the per-frame speed jump of `motion_rules.tres` ✓. A chain move ends within 5 cm and 10° of the guard or the next move's start ✓. A fighting body goes from one clip to the next as a person moves a limb: the speed it had carries over and the way is that of least jerk, never a crossfade from a pose that stands still. A clip has no single-frame leaps: bought and recorded ones are calmed first (about 8 Hz for a walk, a little less for a blow) |
| Secondary action | Additive layers only: breathing, winded heave, hand tremor by wound tier, Ire tremble, lantern swing, NPC fidgets. All are muted during the active window |
| Exaggeration | Grounded for the player and ordinary fights. Exaggerate the **enemy's reaction** (direction-matched stagger, ragdoll, blood, hit-stop), never the player's own body. A death is read from the blow: the body reacts first, larger than in life, then falls in the way of that weapon and part (a club to the head drops it, a thrust folds it over the wound, a cut turns it as it goes down; architecture.md §6.5). Joints keep human limits, always. Ire is the one licensed exception. Squash and stretch only as camera compression, smear on heavy and Ire swings, and in-character monsters |
| Staging | The viewmodel frames the centre of the screen and never covers it during the active window. Camera rotation only when the player cannot aim anyway (melee, reload, sprint, a heavy hit), and every camera effect scales with its setting ✓ |
| Fighting stance | Armed men (brigands, zealot, watchman, villager) never stand upright and square with still arms in a fight; penitents, cross-bearers, sisters and the monsters keep a bearing of their own and only reel when struck. An armed man stands side on, knees bent, the weapon ready, and its weight goes from foot to foot: feet, hips and back come from a recorded boxer, the arms and weapon from the recipe (`content_src/characters/mocap/stances.json`). His parry (`block`) is a drop into the knees with the weapon aslant before the face, not an upright guard. It is never a frozen pose: the guard lives while it is held and gives way when a blow lands on it (`block_hit`). Every blow starts and ends in that stance and is carried by the feet and the hips: a step, a stamp or a pass, never the arms alone. A second hand on a shaft or hilt stays on it; **a free left hand is never still**: it is half closed, hangs a little loose, and in a blow it moves before the chest does (22 to 39 cm in recorded blows) to guard and to balance. A weapon held back before the strike keeps creeping (`hold_drift`) |
| Solid posing | Hands on grips, no weapon through an arm, no hand through a hand: first-person moves are also captured from the side. No "twins": two actors of one archetype never play one clip within 0.1 s of the same phase ✓ |
| Feet on the ground | Within 16 m of the camera whoever stands or walks (P3-170, `FeetOnGround`, `content/rules/feet_on_ground.tres`) sets each foot at its own height on slopes and steps: the hips come down, the legs bend, the sole tilts with the ground. Whoever isn't fighting is also raised out of the floor where a clip of the bought library stands 4 to 5 cm in it, and a foot that hangs is set down. Sitting and lying stay the clip's own |
| Your own body | Looking down, the player sees a tunic, hose and shoes that walk with them (P3-171, `OwnBody`, `content/moves/own_body.tres`), in the wool of the first-person sleeves; walking sideways turns the hips up to 55° and backwards plays the walk in reverse, so that feet never slide. Sun, moon, hearths and lamps throw the body's shadow. No head or arms are seen from inside |
| Appeal | The hands and the weapon are the player's character (traits on the arms, §5.5); enemy silhouettes and telegraphs stay readable in the dark at 10–20 m |

**Evidence:** every motion task delivers `move_strip` or `filmstrip` captures with the weapon tip onion-skinned (dots per frame show spacing and arcs), next to the previous version (§13).

## 6. Creatures

Every new creature is made at film quality from its first version (§1.1), with the kits that already exist: `tools/forge/beasts` (wolf), `dogs`, `birds` (hen, raven) and `hoofed` (horse). For those named in §4.6 a Tripo version may be tried once the budget is open; the better one goes to the taste gate.

The table names the first plan, kept for shapes, heights and behaviour. Where a library animal is given, it lends its proportions or clips, never its mesh.

The library has no bear, goat, realistic hen, crow, squirrel, cat, werewolf, plague mutant or serious demon. Every quadruped in `quaternius-animated-animals` shares 38–51 bone names with the others, with clips for walk, gallop, attack, hit and death, so most gaps can be forged from them. **Scale for this pack: 0.32** (dogs 0.24). The target heights below are at the shoulder and decide in case of doubt.

| Creature | Built from ◆ | How |
|---|---|---|
| Wolf | Own forge (`tools/forge/beasts`), 39,000 triangles | Gaunt, wet, matted fur |
| Village dogs (P3-168) | Own forge (`tools/forge/dogs`), 63,000 triangles | Shaggy, lean, several coats |
| Deer, stag, cow | `deer`, `stag`, `cow` | Scale, paint |
| Sheep, pig | `cow` mesh and clips | Reshape body, head and legs. Sheep 0.75 m, pig 0.80 m. The library's own sheep and pig have only Idle and Jump |
| Goat | `deer` | Shorten legs, beard, swept horns. 0.75 m |
| Horse (P3-164) | Own forge (`tools/forge/hoofed`), 80,000 triangles | One old draught mare, 1.5 m at the withers, sway back, rubbed sores, one blind eye, rope halter. Mane, tail and feather are hair cards |
| Cat | `fox` | Scale 0.13, shorten muzzle and tail. 0.28 m |
| Brown bear | `wolf` | Heavy body, hump, short muzzle and tail, flat feet, slower clips. **1.15 m at the shoulder, 2.0 m long** |
| Squirrel | `fox` at 0.06 | One scurry path, never closer than 5 m |
| Hen (P3-168) | Own forge (`tools/forge/birds`), 19,000 triangles | A bone for every flight feather; scratch, peck, walk, flee and roost |
| Ravens (P3-168) | Own forge (`tools/forge/birds`), 17,000 triangles | Wings that fold and open feather by feather; sit, walk, tear, take off |
| Small birds and far flocks | Light bodies of the same forge | Never closer than about 15 m, flocks as MultiMesh |
| Blighted animals | Forged dog, goat, wolf | Split skin, sulphur eyes, missing fur, silent |
| **Baron Miclet** | Male body | Height 2.25 m, arms ×1.35, wolf head grafted to `Head`, digitigrade legs, rotted noble coat, grave soil. Own segment set. Film quality (§1.1): the player sees him closer than anybody |
| Plague abominations (3) | Male and female bodies | Melted, fused, swollen: a body with a second torso; a crawler; a bloated one. Zombie clips at uneven speed |
| Lesser demon | Female body | Backward-bent legs, goat horns, no face, sulphur cracks |
| Satan (dream) | Never fully shown | A voice, a reflection, a figure seen only in the water |
| Legacy Hollow | The player's recipe | Grey, hollow eyes, their gear, their traits |

**Hide the beast** ◆ (owner, MOOD-14). The Baron is never shown fully lit before he fights: a silhouette against mist, a part caught at the edge of a light, a sign. The grey wolf of Shadow 1–2 (game-design.md §8.7) is a wolf that looks wrong, a forged body of its own (`tools/forge/forge_mist_beast.py`): gaunt, high in the hump, the head low, a ragged mane, torn ears laid sideways, forelegs far too long with long claws, thin hind legs, a stump of a tail; no horse, bear or cartoon. It is read by its outline alone: drawn unlit in a near-black of its own, seen only far off at night. Behind it, during a sighting only, lies a long low drift of grey mist, far wider than the wolf, ragged and uneven, thinning out sideways among the trunks with no curved edge (a few unlit cards, no hue, its own tone; no global night value changes). Its eyes are not lamps: as the head comes round, two points no wider than a pixel, faint and without hue, glint once for under a second, a little brighter when the player carries a light (only blood, fire, demon embers and Cede keep colour). The body forms and goes evenly, grain by grain (the grain moving at the film's 24 a second), never see-through; it turns away over about a second, head, shoulders, hips. No breath cloud: at this distance it read as a stray spark. Prints are the sign, turn about: a long hand, four fingers about 0.17 m wide with claw marks well in front, and a small hind foot with three claws, each a dark solid shape with only a thin broken light on one side, some clearly too large, one stride far too long.

Miclet, the abominations and the demon are the highest art risk in the project. They get their own taste gate (TG6, §13) and 3 rendered alternatives each.

**Baron Miclet, chosen look: "the bowed mane"** (human, 2026-12-23; `tools/forge/baron_looks.py`, version `a`, with the head from `baron_head.py`):

- **Standing** he is tall and bowed in a closed coat down to the ground. His own mane hangs over the bowed head and hides the face. Matted fur on the shoulders, the left sleeve wound in bands, long clawed hands. Nothing gives away the wolf.
- **Attacking** the head comes up: a broad face with a heavy brow, small pale human eyes deep in their sockets, a short muzzle drawn up in a snarl, uneven fangs, torn ears lost in the mane. Dark hide, never a pale or smooth skull: the first head was pale and long and read as a cartoon.
- The mane is hair cards. The look model has about 10,600 triangles. The final model (M3-15) is made with the people forge's skin, cloth, strands and moving face (§1.1), not cut down from it.

## 7. Places

**Grids.** Village megakit: modules 2.0 m wide, walls 3.12 m high, storeys every 3.0 m. Modular ruins: 2.0 × 2.0 m modules, walls stack. Both snap to a 2 m grid, so they combine.

| Place | Kit and key pieces |
|---|---|
| Houses, inn, bakery, rectory, priest's, housekeeper's and herbalist's houses | Walls, corners, chimneys, shutters and doors of the poor houses are forged (`tools/forge/houses`). The poor houses (`poi_house_1` to `_8`, the five rows on the square, herbalist, housekeeper) under low forged thatch (`thatch_roof_*`), without gables or awnings; baker, smith, rectory and priest have forged shingle roofs, and so has the inn (`tools/forge/houses/inn.py`): the largest house of the village, rubble below, timber frame above, deep eaves, a chimney of rubble with a sooty head; inside whitewashed walls with stone round the arched windows, hewn beams and joists one sees the boards of the loft between, worn slabs, a boarded stair. Only the unseen solids still come from the megakit |
| Square | Cobble; well, market stalls, carts, barrels, crates, sacks and wood are forged (`tools/forge/props`), and so are the woven fences of hazel rods round gardens and fields (`wattle_fence_*`, never flat strips): grey boards, undyed cloth, no stripes, no angular sacks; forged pillory; forged market cross on three rings of worn stone steps, leaning, one arm broken off and lying at its foot (`tools/forge/houses/market_cross.py`); forged hides on frames (`hide_frame_a` to `_c`, MOOD-8), beside the stalls, never in a row, each turned its own way |
| Inn interior | All forged (`tools/forge/props/tavern.py`): scrubbed trestle tables cut and ringed by mugs, benches and stools worn hollow, casks with iron hoops, crates and sacks, a cupboard and shelves full of crocks no two alike, tallow candles that have run down their sticks, the rented room's bed, workbench with flasks and drug jars, chest, washbasin and a dim mirror. The fireplace (P3-165, `hearth_inn`, `tools/forge/hearth`): rubble laid over the builder's boxes, burnt clean behind the flames and black with soot over them, a hewn beam, iron dogs, split logs charred through with cracks that glow, ash kept dark so that the fire stays the brightest thing. Shaggy hides (P3-162, `hide_*`, `tools/forge/furs`): one thrown over the rented bed, one before the hearth, small ones on two benches where nobody sits and on a stool. Each is a whole pelt, legs and neck still on, that fell as cloth over just this piece of furniture; brown, worn, uneven, never a neat rug, never white |
| Village gate | Forged (`tools/forge/houses/village_gate.py`): two leaning oak posts and a beam, a stockade of split trunks, a goat's skull over the way, an iron lantern on a chain |
| Gardens and yards | Forged (`tools/forge/props/garden.py`, `herbs.py`, `yard.py`): the herbalist's beds of mullein, mint, henbane and mandrake with frames and racks of drying bundles; cabbages eaten by caterpillars, withered beans on poles, nettles; dung heaps with straw, bones and shards; washing on a line; rakes, forks, signs on smith's iron, milestone, stile. Late autumn everywhere: half of it is dead or going |
| Crossroads | Two ruts crossing, `cross-column`, one `dead-tree-*`, forged mandrake (`tools/forge/craft/root.py`): broad wet leaves in the small hours, brown rags on the mud by day |
| Forge | Forged (`tools/forge/props/smithy.py`, floor `tools/forge/houses/flags.py`): a rubble hearth with a sooty hood and a bed of charcoal that glows from within, a leather bellows on its frame, an anvil on an oak stump, trough, grindstone, tools on the wall, worn slabs trodden with ash |
| Church | Nave forged outside (`tools/forge/houses/church.py`): rubble, dressed stones round doors and windows, buttresses, shingles, a great door of heavy boards on iron straps. Nave forged inside too (`tools/forge/houses/nave.py`): uneven limewash fallen from the stones in places, deep splayed windows, worn slabs, an open timber roof, few benches and an empty middle; the altar candles are its one main light at night (MOOD-3), a candle wheel and the votive block only glimmer, and a small oil lamp before the carved Christ reaches him and nothing else. Wall paintings half under the whitewash (`tools/forge/paint_nave.py`): the bishop stoned by the people of the valley, the vote, Santa Regola without a face, Saint Michael; every face but the bishop's and one more is scratched out. Over the altar hangs an old carved Christ in a long robe, eyes open, pale limewood on dark boards. No opening shows a gap: every kit arch is filled by a splayed stone frame inside the wall (`VillageBuilder.arch_wall`), with the pane or the great doors set behind it; a lit house pane has the shape of its window's glass and burns behind the bars, never before the wall. Tower (`bell_tower`, tools/forge/forge_bell_tower.py; chosen by the owner, 2026-12-25): a plain slender village bell tower of rough stone, two slit windows, paired round arches at the top with the bell in sight, a steep shingle roof with a small iron cross; never a wide flat top, battlements or buttresses (a low square tower looked like a castle). Altar: rough stone block under a stained linen cloth |
| Churchyard | Churned mud with sunken cobbles (MOOD-6), no paved path (MOOD-9). Six kinds of poor wooden cross (`grave_cross_a` to `_f`, their wood by `tools/forge/houses/grave_crosses.py`), crooked and in broken rows, one under a little roof; worn gravestones with a disc, a gabled house or a short cross, a broken one and a fallen one; the pillar for the light of the dead; a fence of split pales with an open gate. Stones, pillar, fence and the crosses of the old graves are one shell (`tools/forge/houses/churchyard.py`, `YARD_FENCE=iron` forges bars and spears instead); the kit's pieces only mark their places. Layout in `content_src/world/graves.json`; the free plots there wait for later graves, two places (`kept_free`) stay empty. A wooden cross with its mound has at most 700 triangles, a mound (`grave_mound_a`, `_b`) at most 400, the open grave (`open_grave`, it lies on the ground and needs no hole) at most 1,400 |
| Manor | Ruins: `wall-broken`, `wall-hole`, `wall-overgrown`, `bookcase-full`, `statue-stag`, `stairs`; `prop-vine*` |
| Barracks | Megakit timber with ruins stone base; `shield-wooden`, `crate-metal`, `weapon-stand` |
| Crypts | Ruins walls, `coffin` ×2.4, `candles-1`, `bones`, `trapdoor` |
| Plague Cave | Cliff and tunnel meshes generated by `tools/forge/forge_cave.py` (no cave kit fits), `chain-coil`, timber from megakit beams |
| Hunter's and madman's huts | Megakit `roof-wooden-*`, `floor-wood-*`; bones, pelts, traps |
| Forest | `pine-1…5` (P3-154, own forge from Poly Haven's young fir: real boughs as cards, their needles 3.6 cm long on small shoots (P3-158; at the true 2.4 cm they run together from a few metres on), about 2,200 to 2,900 triangles near, only the second level casts shadows, only the trunk is solid), `dead-tree-1…5` (P3-155, own forge: standing dead firs with whorls of dry twigs above and broken stubs below, two of them snapped; 1,600 to 4,100 triangles near), `bare-tree-1…5` (P3-155, own forge, the recipe's `gnarled-tree-*`: old broad-leaved trees that fork as trees grow, about 5 to 10 m high as placed, 7,000 to 9,200 triangles near, lighter from 30 and 70 m), `pollard-1…4` (P3-159, own forge: the village's twelve pollards; ribbed trunks on roots, two with a knotted head on the trunk, one of them hollow, two with four or five short thick arms, all with tufts of thin rods as if cut a few years ago; about 4,800 to 7,400 triangles near, lighter from 25 and 60 m), `pine-tall-1…3` (MOOD-10, own forge: the models are 12.7 to 17.5 m high, the placed trees 9.6 to 20.0 m, 14.3 m on average; a bent bare trunk with long furrows and one paler, rain-streaked side, dead snags, and only in the top quarter to third thin drooping boughs with sky between them; one is forked, one has lost its top; along the arrival road they stand in for the firs, one fir in four of one kind staying as low cover (the owner's choice, 2026-12-24; this road only); by day the crowns read as dark and as faintly green as the firs' boughs in the picture (road at noon: 40 against 44 of 255 near, 40 against 41 on the far cards), although the needles' own colour is about twice as light (albedo 0.066 against 0.034 by day, 0.019 against 0.009 by night); near crowns by lantern and by moon are still to be measured, and must not be brighter than the firs; each leans up to 3.5° and no two alike stand side by side; the price of bare trunks: their bodies are 0.24 m in radius on average where the firs in the same places had 0.68 m, so enemies, whose sight stops at bodies only, see further through the wood: 21, 35 and 48 % of the lines of 10, 20 and 30 m are blocked, with the firs 35, 51 and 65 %), `dead-tree-1…5`, `rock-medium-1…3` (own forge from two Poly Haven sets, `tools/forge/forest/rocks.py`: six boulders `forest-boulder-*` of about 3 m at scale 1, bedded up to their greatest girth; each leans with the slope it lies on, so none hangs over it), `fern-1`, `grass-wispy-*`. Average one tree per 60 m², denser on slopes |
| Dance of Death (human, 2026-12-26; GD §12.4) ◆ | One long painted band on the church's outside wall, as our own texture: bone white and soot on old plaster, worn, patches fallen, readable at 15 m by day and at 5 m by lantern. 13 figures for the key cast, a child, a devil with a book. No red in it (2.3), the later arrows included: they are black. Composition may follow the painted dances of Pinzolo and Carisolo; no photo of them is copied or traced |
| Named stones (GD §3) ◆ | Five boulders of 2.5–4 m, forged one by one so that each has its own outline at 60 m in fog: a cock's foot, a bent back, a heel, an axe, a standing messenger. Pale grey granite of their own, clearly lighter than ground and trunks by day and no lamp by night ◆, moss on the north side, no face carved in them |
| Nardis Waterfall (GD §3) ◆ | A tall broken white line on the west wall, seen from the village's west edge in clear air, mist at its foot, a low roar that grows on the way there. One of the palest things of the day picture, never brighter than the sky |
| Snow line (GD §3) ◆ | The snow of the far slopes (`backdrop_rock.gdshader`, mask G) reaches lower at each Shadow level, ragged and thin at its edge, never as a straight line and never on the ground the player walks |
| Autumn (GD §2) ◆ | Stubble and bare earth on the fields, wet leaves in the ruts, white frost in the hollows at dawn that is gone by Prime. The approved slight green of the vegetation stays as it is |
| Homes of the bereaved, bakery, barns (GD §12.4) ◆ | A made bed with a bowl of water; flat loaves and a small St Anthony; larch posts on granite blocks and a hatch between hayloft and stall. The thatch stays (MOOD-7) |
| Dream ("cold moonlight", chosen by the owner, 2026-12-26) | A church upside down over a calm mirror of water in a pale blue-grey haze that sky, far water and depth fog share (#545E69 before tone mapping), the village hanging overhead, dark against it and never lit by the Dream's moon. Light: one shadowed cold moon from behind the altar (the shafts), mist only inside the church, faint cold light under the water, warm light at the altar and along the way, cold light behind the rose window. Candles afloat, on the altar and its step and hanging in the air, every flame on its own wick; flames lean a little toward the player. Drops and ash rise from the water. Standing still calms the water to a mirror; now and then a large slow shadow passes under it, never near the feet. The Dream answers each place: the way's candles behind go out one by one, the moon and window grow, and at the altar the shaft draws in on it. Low: smaller mirror, no moon shadow, mist or ambient occlusion (`GraphicsTuning`). Reduced motion is to calm it once Settings has that switch. Scene `poi_dream`, placed 300 m below the village, freed on waking |
| Dream village (the owner, 2026-12-26) | The same cold moonlight laid over Santa Regola: flat mirror water at the height of the well, floating candles, houses that lean toward the well more with distance, the church tower too long, a second village hanging from the sky. The haze opens at 14 m and closes at 175 m so that the hanging roofs stay readable. The only warmth is the candle in the hand, the candles on the water and the lit house; the held candle shortens visibly and ends in a thread of smoke. Scene `DreamTown`, 600 m below the village |

**Props to make** by route 2, 3 or 4, because the library has no usable asset: mandrake, hanging chains, brazier, each at the bar of §1.1. Hay is the graveyard kit's `hay-bale` ×1.6.

**Identity rule:** each place has one unmistakable landmark visible at 60 m, measured at dawn and by day; at night its light must carry that far (the inn's pole lantern, and the gate's, are amber glass behind iron bars, never a white slab, and dull smoked glass by day; far off a soft point in their colour carries them, and fog weather dims both as it dims all else; the forge mouth is a bed of orange coals with dark gaps in a soot-black hole, never a white or a lit pane): church tower, inn lantern pole, forge glow, herbalist's hanging bundles, manor gate stags, hut smoke.

## 8. Weapons and hand props

Source sizes vary wildly, so scale per row is fixed here. **Only the forge applies it:** forged files are already in metres, and no scene or resource scales them again. Metal is dark, pitted and slightly wet; edges catch light.

| Item | Library asset | Scale | Result |
|---|---|---:|---|
| Knife | Own forge (`tools/forge/weapons`), as every row without a pack name below: iron with hammer marks, black scale and nicked edges, split and greasy wood, wound leather | – | 0.34 m |
| Throwing knife | Own forge | – | 0.28 m |
| Pitchfork | Own forge | – | 1.69 m |
| Club | Own forge | – | 0.79 m |
| Handaxe | Own forge | – | 0.52 m |
| Bow, arrow | Own forge: a yew stave with horn tips, bound with thread; goose feathers | – | 1.0 m, 0.70 m |
| Crossbow | Own forge | – | 0.86 m |
| Bolt | Own forge | – | 0.37 m |
| Arming sword | Own forge | – | 0.95 m |
| Falchion | `quaternius-medieval-weapons` `sword-2` | 0.165 | 0.88 m |
| War hammer | `hammer-small` | 0.175 | 0.76 m |
| Longsword | `claymore`, red blade replaced | 0.19 | 1.25 m |
| Halberd | `kaykit-fantasy-weapons` `halberd` | 0.78 | 2.14 m |
| Buckler | Own forge: hide over boards, an iron boss and rim | – | 0.50 m |
| Heater | `shield-heater` | 0.29 | 0.74 m |
| Hand lantern | Own forge (`tools/forge/lantern`): beaten sheet iron, sooty horn panes with the flame as a soft bright spot behind them, never an even yellow card | – | 0.33 m |
| Torch | Own forge: tow and pitch bound with wire on a rough stave | – | 0.65 m |
| Bear trap | `quaternius-modular-ruins` `bear-trap-open`, `-closed` | 0.45 | 0.64 m |
| Garlic, relic, bandage | No usable asset | – | Blender, or Tripo for the relic: at the bar of §1.1, since the hand holds them close to the eye |
| Staff and hand bell (watchman) | No usable asset | – | Forge: 1.7 m staff, 0.12 m bell |

## 9. Performance budget

**Target ◆:** 60 FPS (16.6 ms) at 1920 × 1080 on an RTX 2060 class PC (question Q6). The development machine is an RTX 4070 Laptop, which is faster, so a build passes there only at **8.5 ms or less of GPU time** ◆. That ratio is an assumption until someone measures on real target hardware.

The player picks a Graphics level: Low (FSR 2 from 59 %, no SSIL, smaller shadows and coarser fog), High (the default, FSR 2 from 77 %) or Cinematic (High's resolution and fog, with finer and larger shadows, 8 shadow-casting lamps instead of 4, and trees that keep their fuller levels 1.6 times as far). Tools and tests run on High. On High and Cinematic the camera has a film focus in quiet close moments (`FocusBlur`): behind the subject softens a little (strength 0.045: the plaster keeps its grain, a stronger blur looks polished) while bandaging, interacting, in dialogue, ritual or execution, or when looking at a living person close by; far blur only, never while an enemy is alert or fighting, never in the Dream, never on Low. On High and Cinematic puddles mirror lit windows and lamps by night (screen-space reflections, `g_puddle_mirror`); by day they keep the painted sky. Up to 7 m the living have pores and oily patches on bare skin and wet eyes (`skin_sheen` in `master_skin`); the dead and monsters do not.

| Resource | Limit in any frame |
|---|---|
| Triangles after LOD | 2.0 million |
| Draw calls | 2,500 |
| Animated characters and animals at full rate | 24 |
| Shadow-casting lights | Moon or sun plus 4 local lights, 8 on Cinematic (a faint lamp takes none) |
| Decals in view | 200, pool of 256 |
| GPU particles | 20,000 |
| Texture memory | 2.5 GB |
| Game repository assets | 1.5 GB in total, 10 MB per file |

**One model:** as in §1.1. `tools/validate/assets.py` stops a single asset at 100,000 triangles and any file at 10 MB; the tests of each forge hold their own limits. A person farther than 7 m shows the light body (`content/rules/body_distance.tres`).

Fog is also a tool: beyond the visibility range in §2.2 nothing needs detail. Trees switch to LOD1 at 25 m, LOD2 at 60 m, and a billboard at 110 m (Cinematic: 1.6 times these). A `MultiMesh` has one level for all its instances, so vegetation is cut into 16 m cells (architecture.md §8.1).

## 10. Blood, fire and fog

- **Blood** stays on steel, clothes and cobbles until rain or washing removes it. GPU particle burst, then decals from the `kenney-splat-pack` shapes, repainted. Wet red for 120 s, then dried dark red; erased by rain outdoors. On characters and weapons it is the `blood_amount` parameter. On a held blade or head the stain lies in runs and patches with steel between them and takes the place of the steel colour where it lies (no white sheen): fresh is a dark wet red, dried a maroon to brown-black, and both must stay red through the grade, never grey, black, copper or bright paint (`blood_held_*` in `shaders/inc/blood.gdshaderinc`). No blood surface glints pale under a lamp: a raw stump has the soft sheen of soaked cloth.
- **Wounds show the weapon that made them.** Sword: a long open cut. Knife, thrown knife and thrust: a short slit. Hand axe: a wedge. Pitchfork: one ragged hole for each tine that lands. Arrow and bolt: a small ring round the shaft. Club: never a cut, but a bruise or a crushed, soaked place, on a killing blow a caved-in crown or a broken limb; its blood flies in coarse clots.
- **Standard combat** maims: sprays, stains, stagger, torn cloth; a killing cut can take a limb or the head. **Ire** severs at will: limbs become physics bodies, stumps spray for 3 s. Children never sever, spray or leave close-up decals.
- **Living flames** (MOOD-17): every flame moves by one function (`FlameMotion`): slow uneven noise, now and then a draught that bends it and lets it recover, no beat, under three flashes a second, mean brightness unchanged. Flame shape, light energy, a slight shift of colour (dimmer is redder) and the light's place move together, so flame, light and shadows agree: up to five centimetres at a hearth, under two at a candle, and only near the player. The owner wants the fire really alive: its light swings by about a fifth either way. The glass of a lantern brightens and dims with its own light. Candles are slim teardrops with a dark wick, a bright core and a blue foot, dancing with short trembles, one on every burning wick (`content/light/living_flames.tres`). The hearth splits into tongues that tear off; the smithy throws a few sparks and its coals breathe; lantern flames are calm behind their panes. The hand lantern moves very little. No glowing blobs. A lamp's range, and whether it counts for the rules, never move. For the rules a lamp stands where it was placed (`FlameMotion.home_of`). A flame that is out, hidden or far from the eye rests. Exceptions: the flames of two ambush tells (the walking torches and the lights that come on) keep their own even pulse, because they are signals to the player; the holders without a candle (the rented room's workbench) have no flame; the forest tell candles are unchanged; a tell that takes the hand flame over gutters in its own colour as before. Captures see the flames at rest (`--flame-live` wakes them). The wax just under a flame glows warm and each group of candles indoors has a small shadowless light for its holder and table (look only, no rule sees it; a room's brightness stays within 3 % of the approved night).
- **Fire:** `kenney-particle-pack` flames recoloured to amber, plus a light with noise flicker. Burning ground darkens and steams in rain.
- **Smoke, dust:** `kenney-smoke-particles`, low opacity.
- **Smoke over the roofs** (P3-167; `HearthSmoke`, `content/rules/hearth_smoke.tres`, `content_src/world/hearths.json`, `shaders/hearth_smoke.gdshader`): every house with a fire smokes, a dense plume from a stone chimney, a low, thin seep along the ridge of a thatched house that has none, as poor houses had. Each fire keeps its household's hours: the baker's oven before dawn, the forge by day, supper in the evening, embers at night. One tone vanishes before hills or sky, so the smoke is pale before the woods and dark before the day's sky, by the height one looks at; at night it is a grey a little above the sky. It bends with the weather's wind and thins in it. Looks only: it hides nobody and nothing reads it.
- **Animals in the village** (P3-168; `VillageRavens`, `VillageHens`, `VillageDogs`, `content/rules/village_{ravens,hens,dogs}.tres`; bodies from `tools/forge/birds` and `tools/forge/dogs`): ravens sit on roofs and carcass frames, pick at the ground, go up when one walks at them, come to the dead, and at night stand in one row on the church's ridge, all looking down at the village. Hens keep to their houses and run from feet. Three lean, rough-coated dogs (grey, dark, pied) lie at the smithy, the inn and a house on the square, make their rounds by day, back off growling from a bloody player, and bark at whoever comes near at night. Nobody can hurt them and nothing in the fights reads them; the bark does not alarm the watch (`alarm_noise_m` 0). Colours stay as muted as the ground they stand on; only the hen's comb keeps a touch of red.
- **Breath in the cold air** (P3-161; `ColdBreath`, `content/light/cold_breath_tuning.tres`, `shaders/cold_breath.gdshader`): outside, the living near the camera (villagers, brigands, penitents, the watch, wolves; an archetype's `breathes`) let go of a small grey wisp with every breath, quicker and more when they fight or run; it drifts, spreads and is gone after about a second and a half. The revived, shades, straw men and demons have none: a figure at night without breath is dead. The player's own is hardly there at rest and a thin haze after running, never enough to hide an enemy. Clear by night and in the early morning, a third of that around noon, none inside a building. It takes the light of lamps and torches near it and has no colour of its own.
- **Fog:** Godot volumetric fog, with fog volumes in hollows, the cave mouth and the crypts.
- **Far hills:** forested slopes in layers, each paler than the one before and never brighter than the sky. Far trees are single cards, and ground that is not loaded yet has a cheap stand-in of the same colour (`content/light/far_land_tuning.tres`). On it a road is one unbroken pale band, taken from the splat's own track, not broken into dashes as the narrow road maps are at that distance (VIS-16).

## 11. Sound

**Silence is the default.** Wind, crows, the distant hammer, the bell. Music is rare. It comes from the Shadow (its layers replace the synthesised drone), a ceded sin, the larger fights (night ambushes; never wolves, a bear or one watchman, the daytime woods or the pillory), songs heard in the world, and a few set moments (the south road, the Dream, dusk and dawn, the village square, the sun going black, death and the endings). One piece plays at a time and every change fades. Bleeding out and a child's death silence it, but a ceded sin's piece is still heard while bleeding out.

**Music style** (human, 2026-12-23): a dark ambient and dungeon synth hybrid. Muffled, grainy and cavernous, never clean or orchestral.

**Music files are private** (human, 2026-12-23): the human composes them and they live in `assets/audio/music/`, which git ignores. Never commit one, also not under another path or inside a capture. A checkout without them must still run and pass its tests. The committed table of tracks (names, loop points, mix levels) is `content/audio/music_table.json`, made by `tools/audio/make_music_table.py`; the timing numbers are `content/audio/music_tuning.tres`; the player is `src/audio/music_director.gd` (`Audio.music`, console command `music`).

### 11.1 From the library

Agents cannot hear. Choose by name, length and level, check the spectrogram, and bring every choice to the audio taste gate.

| Need | Files |
|---|---|
| Forest, outdoor beds | `auldhame`: `forest-1`, `forest-2`, `outdoor-1`, `outdoor-2`, `tree`; `owlishmedia-sound-effects`: `night-crickets-ambience-on-rural-property` |
| Wind and rain | `auldhame`: `storm-1`, `storm-2` (layer and filter) |
| Crypt and cave | `auldhame`: `mine-1`, `mine-2`, `pit-haunting`, `pit-haunting-2`, `pit-drone`, `tomb-open`, `tomb-knock-1`, `-2`, `bones-spill` |
| Dream | `auldhame`: `dream`, `underwater`, `fall-to-underworld` |
| Crows, dog | `auldhame`: `crow`, `bird-in-tree`, `dog`; `pixelboy-western-fps-2d`: `raven-1`, `raven-2` |
| Doors, gates, locks | `auldhame`: `door-*`, `gate-*`, `chain-unlock`, `keys`, `lock-break`, `trapdoor`; `kenney-rpg-audio`: `door-*` |
| Steps | `kenney-impact-sounds`: `footstep-*` (concrete, grass, wood, snow); `rubberduck-100-sfx-2`: `footstep-wet-*` for mud |
| Blades, shields, helms | `kenney-foley-sounds`: `sword-*`, `sword-metal-*`, `hit-helmet-*`; `artisticdude-rpg-sound-pack`: `sword-unsheathe-*`, `swing-*`, `chainmail-*`; `kenney-impact-sounds`: `impact-plank-medium-*`, `impact-metal-*` |
| Flesh | `kenney-rpg-audio`: `knife-slice-*`; `owlishmedia-sound-effects`: `fruit-1…3`; `rubberduck-80-rpg-sfx`: `creature-slime-*`; `kenney-impact-sounds`: `impact-soft-*`, `impact-punch-*` |
| Beasts, Miclet | `artisticdude-rpg-sound-pack`: `gutteral-beast-mnstr-*`, `misc-wolfman`; `rubberduck-80-rpg-sfx`: `creature-roar-*`; `auldhame`: `pit-growl*`, pitched down and layered |
| Crossbow crank | `wyzowl-sfx-kit`: `mechanical-ratchet-heavy`, repeated |
| Breath, effort, fear | `owlishmedia-sound-effects`: `breath-*`, `scared-breathing`, `gasp-1`, `cough-*`, `scream`; `pixelboy-western-fps-2d`: `scream-*` |
| Bandage, cloth, paper | `auldhame`: `bandage-rip`, `paper-tear`; `kenney-rpg-audio`: `cloth-*`, `book-*` |

### 11.2 Not in the library ◆

| Missing | Solution | Owner |
|---|---|---|
| Church bell with a long tail | Additive synthesis from bell partials, `tools/audio/synth_bell.py` | Agent |
| Hurdy-gurdy drones, 6 Shadow layers | Bowed-string synthesis with a buzzing bridge, `synth_drone.py` | Agent |
| Fire loop, wind bed, rain on roofs, river | Filtered noise, `synth_ambience.py` | Agent |
| Subterranean rumbles | Layer below 60 Hz from Shadow 3, louder near crypts and the cave, `synth_drone.py` | Agent |
| Smith's hammer | `kenney-impact-sounds` `impact-metal-heavy-*` plus a synthesised ring | Agent |
| Bow string, arrow flight | Synthesised pluck plus whoosh | Agent |
| Wolf, goat, sheep, pig, hen, cow, horse, bear, dog | **Filled** by approved recordings (`tools/audio/make_voices.py`). Wolf bite, yelp and death stay synthesised | Agent |
| Villager barks: greetings, warnings, pain, prayer | **Filled** by approved recordings: pain, death, fear, weeping, coughing, laughs, a greeting, "Stop", chanting, mob and inn murmur. **Still missing:** prayer in Latin | Agent; the prayer by the human |
| Whispers in the Dream | Breath samples, granular, reversed (approved whisper recordings now serve the ambush, `cue_ambush_whisper`) | Agent |

Everything is exported as 48 kHz `.ogg`, mono for anything placed in the world. Loudness: ambience −30 LUFS, voices −20, combat peaks at −6 dBFS.

### 11.3 CC0 shortlist for voices and animals

**Superseded for every row filled in §11.2** (2026-12-23): the human listened and approved 67 other recordings, listed with their sources in `content_src/assets/manifest/voices_audio.json`. Do not fetch the unlistened candidates below for those rows. The Latin prayer row is still open.

The licence was read on each linked page on 2026-12-17: CC0, or US public domain for the two US services. **Nobody has listened to them yet**; they were chosen by title and description. TG5 decides.

| Sound | Candidates | Download |
|---|---|---|
| Wolf howl | [Wolf howls](https://commons.wikimedia.org/wiki/File:Wolf_howls.ogg), US Fish & Wildlife, 28 s; [Yellowstone wolves](https://www.nps.gov/yell/learn/photosmultimedia/sounds-wolves.htm), US park service | Agent |
| Wolf growl | [Dog growl](https://freesound.org/people/sofial1224/sounds/446928/), pitched down; [Werewolf growl](https://freesound.org/people/ketamineface/sounds/242057/), a human voice, for Miclet's beasts | Human |
| Bear | [Grizzly growls and roar](https://www.nps.gov/yell/learn/photosmultimedia/grizzlysounds.htm), US park service; [Bear angry growl](https://freesound.org/people/celldroid/sounds/763026/) | Agent; second one human |
| Dogs | [Barking dog](https://bigsoundbank.com/barking-dog-s0916.html), [Pack of dogs](https://bigsoundbank.com/pack-of-dogs-s2953.html) | Human |
| Goat | [Bleating goat](https://bigsoundbank.com/bleating-goat-1-s0279.html), [Goat and kid](https://bigsoundbank.com/goat-and-young-goat-s1377.html) | Human |
| Sheep | [Sheep 1](https://bigsoundbank.com/sheep-1-s2343.html), [Sheep outdoors](https://freesound.org/people/Yuval/sounds/210511/) | Human |
| Pig | [Pig grunting](https://freesound.org/people/felix.blume/sounds/158746/), [Pig squealing](https://freesound.org/people/TheAcidRomance/sounds/260640/) | Human |
| Hen | [Henhouse](https://bigsoundbank.com/henhouse-s0282.html), [Hen scared](https://bigsoundbank.com/hen-scared-s1040.html) | Human |
| Cow | [Cow moos](https://bigsoundbank.com/cow-moos-s0546.html), [Cows lowing](https://freesound.org/people/spurioustransients/sounds/513560/) | Human |
| Man: pain | [Male grunts](https://freesound.org/people/Kodack/sounds/256603/), [Pain grunts, a numbered series](https://freesound.org/people/MrFossy/sounds/547209/) | Human |
| Man: death | [Male death scream](https://freesound.org/people/Thanra/sounds/178313/), [Male death 3](https://freesound.org/people/scorpion67890/sounds/396800/), [Strangled man](https://bigsoundbank.com/strangled-man-1-s1639.html) | Human |
| Woman: pain, scream | [Combat pain](https://freesound.org/people/mvVoiceActing/sounds/218190/), [Female hurt](https://freesound.org/people/birdOfTheNorth/sounds/577969/), [Scream of fear](https://freesound.org/people/The_Sound_Side/sounds/319258/) | Human |
| Crowd in panic | [Crowd in panic](https://freesound.org/people/IENBA/sounds/491405/), [Crowd panic](https://freesound.org/people/belthazarus/sounds/435716/) | Human |
| Crowd murmur, inn | [Crowd murmur](https://freesound.org/people/trezz77/sounds/546676/), a modern foyer: low in the mix, no clear words | Human |
| Greetings | [Greetings](https://freesound.org/people/theuncertainman/sounds/429038/), [What can I do for you](https://freesound.org/people/theuncertainman/sounds/458074/), [Village girl lines](https://freesound.org/people/mvVoiceActing/sounds/368386/) | Human |
| Whisper, cough | [Whisper](https://bigsoundbank.com/whisper-1-s3255.html), [Man cough](https://bigsoundbank.com/man-cough-s0488.html), [Woman cough](https://bigsoundbank.com/woman-cough-s0654.html) | Human |
| Prayer in Latin | [Pater Noster](https://freesound.org/people/cormi/sounds/113654/), [Credo](https://freesound.org/people/cormi/sounds/113653/): layer several copies for a congregation | Human |

- **Why the human downloads most of them:** Freesound asks for a login, and BigSoundBank closes its audio folder to robots.
- **Barks are thin** ◆. No CC0 guard calls, threats, merchant lines or Italian lines were found. So villagers speak through short wordless sounds (gasp, grunt, scream, cough, murmured prayer) and the words appear as subtitles. The few spoken lines above are English and may break the tone: use them only if TG5 likes them.
- **Not allowed, although they come up first:** `wolf-growl.wav` by newagesoup, all voice packs by SoundBiterSFX, "Well Met Friend" and "To Arms!" by theuncertainman, "Medieval market" by Metzik (all CC-BY). Also avoid "Crowded street at medieval market" by bolkmar (marked CC0, but the text asks for share-alike) and anything called Wilhelm scream.
- Not searched: OpenGameArt, whose robots file turns AI agents away, and Kenney and itch.io, which refused access. The human can look there.

## 12. Interface

- **Woodcut indicators:** white-on-ink linocut symbols, 1-colour, 64 px at 1080p, fading in over 0.2 s and out over 0.8 s. The library has no set that fits; draw them as SVG in `content_src/ui/`. Input glyphs from `kenney-input-prompts`, recoloured.
- **Journal:** warm parchment, brown ink, hand-drawn map of the valley that fills in. Illustrations in the style of 15th-century woodcuts.
- **Type:** one blackletter for titles only (UnifrakturCook) and one humanist serif for reading (EB Garamond). Both are approved (human, 2026-12-17) and come from `github.com/google/fonts`, folders `ofl/unifrakturcook` and `ofl/ebgaramond`. Keep each `OFL.txt` next to its font in `assets/ui/fonts/` and leave the files unchanged: the name UnifrakturCook is reserved. Body text at least 24 px at 1080p.
- **The Cede prompt** is the only red element in the interface; "seeing red", which follows from accepting Ire's Cede, is that Sin's own effect.
- **A worse wound** flashes dark, with no hue: near-black screen edges and a half-second dim of the view, under the interface (owner, 2026-12-22).

## 13. Reviews by the human

**First question of every review of something new: does it stand beside today's people, houses and things without looking older (§1.1)?** If not, it goes back, whatever its task says.

Agents can check budgets, not taste. Work that depends on these stops until the human answers. Each gate presents 2–3 rendered alternatives, never one.

| Gate | When | What is shown |
|---|---|---|
| **TG1 Look** | Milestone 1 | One house, mud, pine and lantern: day, dusk, night, rain, at three woodcut strengths |
| **TG2 People** | Milestone 1 | Six villagers, front, side, face and walking |
| **TG3 Combat** | Milestone 2 | Playable arena build and 4 swing filmstrips |
| **TG4 Gore** | Milestone 2 | Standard maim and Ire dismemberment |
| **TG5 Sound** | Milestone 1, then 3 | A 3-minute recording: day, dusk bell, night, Shadow layers |
| **TG6 Monsters** | Before Milestone 3 uses Miclet | 3 Miclets; later 3 of each abomination and demon |
| **TG7 Slice** | Milestone 4 | The slice itself |

**Evidence for every visual task:** PNGs from `tools/capture/` (architecture.md §12), at the target resolution, next to the previous version. "It should look right" is not evidence. The agent that made an image may not be the one who approves it.
