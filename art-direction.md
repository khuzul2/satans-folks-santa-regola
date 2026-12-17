# Art Direction: Satan's Folks: Santa Regola

How the game looks and sounds, which library assets become what, and how the missing ones get made. Design: [game-design.md](game-design.md). Code and tools: [architecture.md](architecture.md). Order of work: [implementation-plan.md](implementation-plan.md).

All asset names, sizes and triangle counts below were read from the library index at commit `b632f9e` on 2026-12-17.

**What is locked:** only §1 and the first bullets of §10 and §11 restate the GDD. Everything else is decided here and may be tuned, with or without a **◆**.

---

## 1. The look

**70% PBR, 30% woodcut.** Low-to-mid-poly, angular geometry lit by modern physically based light. Wet mud, cold fog, tallow amber and wet crimson do most of the work. The woodcut part is restrained: painterly albedo, chiselled normals, charcoal hatching in shadow, ink only in crevices and only up close.

| Do | Never |
|---|---|
| Faceted bevels, readable silhouettes, sharply sculpted faces | Smooth toy shapes, big cartoon eyes, bright flat colour |
| Roughness and wetness that behave physically | Raw photo scans on low-poly meshes |
| Hatching that lives in shadow and fades with distance | Comic-book outlines around everything |
| One warm light against cold dark | Evenly lit night scenes |
| Damage, mud, soot, repair marks | Clean or new-looking surfaces |

**Squint test:** at 25% size a frame should read as a dark engraving with one or two warm or red accents. **Silhouette test:** every enemy type is identifiable as a black shape at 20 m.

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

### 2.2 Light through the cycle ◆

| Phase | Key light | Fog | Notes |
|---|---|---|---|
| Dawn | Low, `#C9A48A`, weak | Thick, 60 m visibility | Reveals last night's blood |
| Day | Overcast, `#B9C0C6` | 220 m | Never sunny and blue |
| Dusk | `#B0673F` sinking to `#3F4A5C` | 120 m | Windows light one by one |
| Night | Moon `#7F93AD`, about 0.5% of day | 45 m, light sources to 60 m | Playable without a light, but only just |

**The Shadow grades the world** ◆: 1 neutral; 2 fog +10%; 3 slight green in shadows, crows gather; 4 desaturated, amber turns dirtier; 5 fog lies low and moves against the wind; 6 the sky is dark red-brown and the moon is gone.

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
- Global shader parameters (`g_wetness`, `g_shadow_level`, `g_time_of_day`, `g_wind`) are written only by `WorldEnvironmentController`.

## 4. The asset library

Private repository: `https://github.com/khuzul2/assets_for_games`. 41,629 assets in 334 packs, **all CC0**, checked in `index/packs.json`. Because of that, copied files may live in the public game repository. Credit the authors in the game anyway.

### 4.1 Getting assets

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

### 4.2 Allowed packs

The library mixes many styles. Use only these packs; anything else needs an entry in this table first.

| Pack | Used for | Surfaces | Treatment |
|---|---|---|---|
| `quaternius-medieval-village-megakit` (176) | All village buildings | Textured PBR trim sheets | Master shader, desaturate, darken |
| `quaternius-fantasy-props-megakit` (94) | Interiors, props | Textured PBR trim sheets | Same |
| `quaternius-stylized-nature-megakit` (68) | Pines, dead trees, rocks, ferns, grass | Textured | Same; pines to black-green |
| `quaternius-modular-ruins` (91) | Church, manor, crypts, bear traps | Flat colour | Triplanar stone and wood |
| `quaternius-universal-base-characters` (10) | Every human and humanoid body, hair, beards | Textured | Forge (§5) |
| `quaternius-universal-animation-library`, `-2` (43 clips each) | All humanoid animation | – | Use the file `mannequin-animations`, **not** `mannequin-animations-root-motion`, which has the same clip names. Imported once, shared |
| `quaternius-animated-animals` (12) | Wolf, dog, deer, stag, cow; seeds for bear, goat, cat | Flat colour | Forge (§6) |
| `quaternius-medieval-weapons` (24) | Most weapons | Flat colour | Triplanar metal and wood, scale |
| `quaternius-medieval-village` (44) | `bell`, `well`, `market-stand-1`, `market-stand-2` only | Flat colour | Its whole buildings are miniatures: do not use |
| `kenney-graveyard-kit` (91) | Altar, hay bales, cross, coffins, gravestones, iron fence, crypt shells, hand lantern | Palette texture | Replace material, scale |
| `kaykit-fantasy-weapons`, `kaykit-adventurers` | Halberd; crossbow, bolts, quiver | Palette texture | Replace material |
| `kenney-animated-characters-bundle` | `accessory-pitchfork` only | Flat colour | Replace material |
| `quaternius-animated-knight` | `club` only | Flat colour | Replace material |
| `quaternius-medieval-dungeon` | `bones` and similar crypt dressing | Flat colour | Triplanar |
| `kaykit-resource-bits`, `kaykit-restaurant` | Small food and ore items | Palette texture | Replace material |
| `kaykit-mixed-bag-2` | `ornate-mirror` only | Palette texture | Replace material, scale |
| `polyhaven`, `ambientcg` **materials** | Source for terrain and triplanar sets | Photo scans | **Must pass the paint filter (§4.3)** |

**Allowed 2D packs:** `kenney-splat-pack`, `kenney-particle-pack`, `kenney-smoke-particles`, `kenney-input-prompts`.
**Allowed sound packs:** `auldhame`, `owlishmedia-sound-effects`, `artisticdude-rpg-sound-pack`, `rubberduck-80-rpg-sfx`, `rubberduck-100-sfx-2`, `wyzowl-sfx-kit`, `kenney-rpg-audio`, `kenney-foley-sounds`, `kenney-impact-sounds`, `pixelboy-western-fps-2d`.

**Banned:** `quaternius-ultimate-monsters`, `-cute-monsters` and all `kenney-mini-*`, `-cube-*`, `-blocky-*`, `kaykit-*` characters (toy proportions); `quaternius-modular-men` and `-women` (modern clothes, different skeleton); Poly Haven **models** (20,000–190,000 triangles of photo scan; only with a decimated and painted version approved at a taste gate); the **pictures** in `pixelboy-*` and other pixel-art packs; all `music/` (41 tracks from one pixel-art RPG pack. Nobody here has heard them; the GDD asks for silence and Shadow drones instead).

### 4.3 The paint filter ◆

The GDD forbids photo noise on low-poly meshes, and every tiling material in the library is a photo scan. `tools/forge/paint_textures.py` converts them: an edge-preserving Kuwahara filter on albedo, posterised to about 24 values with palette pull; normals low-passed and then sharpened along strong edges; **roughness left untouched**, as the GDD requires.

| Output set | Source materials |
|---|---|
| `tex_mud`, `tex_mud_leaves` | `brown-mud-dry`, `brown-mud-leaves-01` |
| `tex_forest_floor`, `tex_needles` | `forrest-ground-01`, `forest-ground-04`, `forest-leaves-02` |
| `tex_cobble`, `tex_cobble_moss` | `cobblestone-floor-08`, `mossy-cobblestone` |
| `tex_rock`, `tex_rock_moss` | `rocky-terrain-02`, `aerial-rocks-02`, `mossy-rock` |
| `tex_church_stone`, `tex_ruin_stone` | `medieval-blocks-03`, `castle-wall-slates` |
| `tex_timber`, `tex_planks` | `rough-wood`, `weathered-brown-planks` |
| `tex_iron`, `tex_rust` | `ambientcg` `metal-032`, `rusty-metal-02` |
| `tex_snow` | `snow-02`, upper slopes only |
| `tex_cloth` | `ambientcg` `fabric-030` |
| `tex_hatch` | None: drawn by the script, 4 densities in one texture |

## 5. Humans

### 5.1 What was proven

A prototype built on 2026-12-17 turned `superhero-male-full-body` into a clothed peasant with a Blender 5.3 script:

- Tunic, hose and boots made by copying and offsetting body faces. Body, tunic, hose and boots together: **3,699 triangles**. Eyes and eyebrows add 1,752 and must be reduced.
- No unweighted vertices. Imported into Godot 4.7, it played `Sword_Regular_A` from the animation library with no retargeting.
- Severing an arm and spawning it as a separate limb worked with one mesh and one shader parameter.

**What the prototype got wrong, and the real tool must fix:** the heroic muscles show through the cloth; toes show through the boots; jagged gaps at wrists and boot tops; a stray `Icosphere` mesh comes in with the import and must be deleted.

### 5.2 Skeleton contract

All bodies, hair and both animation libraries share the **same 65 bones in the same order** (`root, pelvis, spine_01…03, neck_01, Head, clavicle_l…`). This is the humanoid skeleton of the game. **No asset may add, remove, rename or reorder a bone.** Extra parts (tails, horns, second arms) hang from existing bones.

Rest poses differ between bodies and animation library: up to 23° at the neck and 8 cm at the shoulders. Played directly, hands land within 2–4 cm and feet within 8 cm of the original. Only the pelvis has a position track. Consequence: use clips as they are, and correct feet with foot IK and weapon grips with hand IK.

### 5.3 The villager forge ◆

`tools/forge/forge_humanoid.py`, driven by one recipe file per character (`content_src/characters/<id>.json`). Steps:

1. **Import** the male or female body. Delete stray objects.
2. **Reshape:** smooth muscle definition on torso and limbs, then apply build parameters: height 0.90–1.08, shoulders, belly, stoop, limb thickness, age. Children: height 0.62–0.75, head ×1.15, undetailed body.
3. **Face:** 6 shape presets per body (nose, jaw, brow, cheek, age) with a mix value. Keep at least 900 triangles in the head. Faces carry the art style.
4. **Dress** from garments, each an offset shell: hose, tunic, long skirt, apron, cloak, hood, coif, belt, gambeson, mail, tabard, boots, gloves, priest's cassock, headscarf. Boots and gloves are closed shapes, not offset toes and fingers. Garments overlap by at least 2 cm at wrist, neck and boot.
5. **Cull** body faces under cloth.
6. **Slice** into 13 dismemberment segments along fixed planes, through cloth and body together, and add closed stump caps on both sides of each cut. Write segment ids, wear mask and cap markers to UV2 exactly as defined in architecture.md §6.4. **Blender's glTF export flips V (tested): write `1 − value` into the V channel.**
7. **Hair** from the library pieces, reduced to 600 triangles or fewer.
8. **Reduce** to budget: **≤ 4,000 triangles including clothes, hair and eyes.** LOD1 ≤ 1,800, LOD2 ≤ 600.
9. **Bake** one 1024 px atlas per character, painted by the filter in §4.3.
10. **Export** one mesh, one surface, one skeleton. Then render a contact sheet: front, side, back, face, and two action poses.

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

**Animation coverage.** The two files hold 85 different clips (`A_TPose` is in both). They cover walking, jogging, sprinting, crouching, sitting, talking, lantern and shield idles, sword chains, block, shield dash, throw, kick-like hooks, knockback, hits, one death, farming, chopping, carrying, lying to idle, and zombie movement. Godot renames them on import: **`Walk_Loop` becomes `Walk` and loops automatically.** Missing: kneeling in prayer, bow and crossbow, thrusting with a two-handed pole, cowering, sweeping, hammering at a forge, being pilloried. Make those with `tools/forge/pose_clips.py`, which keys poses on the 65-bone skeleton from `content_src/characters/poses/*.json`; use ragdolls for death variety.

### 5.5 First-person arms ◆

The player's arms are the forearms and hands of the body, on the same skeleton: first cut from the library body, later replaced by the forged one with sleeves and gloves. Each of the four traits has two visible stages on them. **The weapon leads and the arms follow:** each move is a curve of weapon positions and rotations stored in data (architecture.md §6.2), and two-bone IK places the hands on grip markers. This suits agents, because a swing is tuned by changing numbers and looking at a filmstrip, not by hand-animating.

## 6. Creatures

The library has no bear, goat, realistic hen, crow, squirrel, cat, werewolf, plague mutant or serious demon. Every quadruped in `quaternius-animated-animals` shares 38–51 bone names with the others, with clips for walk, gallop, attack, hit and death, so most gaps can be forged from them. **Scale for this pack: 0.32** (dogs 0.24). The target heights below are at the shoulder and decide in case of doubt.

| Creature | Built from ◆ | How |
|---|---|---|
| Wolf | `wolf` (1,962 tris) | Scale, painted fur, gaunter ribs |
| Village dogs | `husky` | Scale 0.24, shaggier, 3 coats |
| Deer, stag, cow | `deer`, `stag`, `cow` | Scale, paint |
| Sheep, pig | `cow` mesh and clips | Reshape body, head and legs. Sheep 0.75 m, pig 0.80 m. The library's own sheep and pig have only Idle and Jump |
| Goat | `deer` | Shorten legs, beard, swept horns. 0.75 m |
| Cat | `fox` | Scale 0.13, shorten muzzle and tail. 0.28 m |
| Brown bear | `wolf` | Heavy body, hump, short muzzle and tail, flat feet, slower clips. **1.15 m at the shoulder, 2.0 m long** |
| Squirrel | `fox` at 0.06 | One scurry path, never closer than 5 m |
| Hen | New, 250 triangles | Simple mesh, 6 bones, peck, walk and flap keyed by script |
| Crows, small birds | New, 60 triangles | Wing flap in the vertex shader, flocks as MultiMesh |
| Blighted animals | Forged dog, goat, wolf | Split skin, sulphur eyes, missing fur, silent |
| **Baron Miclet** | Male body | Height 2.25 m, arms ×1.35, wolf head grafted to `Head`, digitigrade legs, rotted noble coat, grave soil. Own segment set. 6,000 triangles |
| Plague abominations (3) | Male and female bodies | Melted, fused, swollen: a body with a second torso; a crawler; a bloated one. Zombie clips at uneven speed |
| Lesser demon | Female body | Backward-bent legs, goat horns, no face, sulphur cracks |
| Satan (dream) | Never fully shown | A voice, a reflection, a figure seen only in the water |
| Legacy Hollow | The player's recipe | Grey, hollow eyes, their gear, their traits |

Miclet, the abominations and the demon are the highest art risk in the project. They get their own taste gate (TG6, §13) and 3 rendered alternatives each.

## 7. Places

**Grids.** Village megakit: modules 2.0 m wide, walls 3.12 m high, storeys every 3.0 m. Modular ruins: 2.0 × 2.0 m modules, walls stack. Both snap to a 2 m grid, so they combine.

| Place | Kit and key pieces |
|---|---|
| Houses, inn, bakery, rectory, priest's, housekeeper's and herbalist's houses | Megakit: `wall-plaster-*`, `wall-uneven-brick-*`, `door-*`, `window-shutters-*`, `roof-round-tiles-*`, `overhang-*`, `stair-interior-*`. Roof tiles re-tinted to wet slate |
| Square | Cobble; `well` ×2.0 and `market-stand-1` ×2.2 from `quaternius-medieval-village`; `stall-cart-empty`, `prop-wagon`; forged pillory |
| Inn interior | Props megakit: `bed-twin1`, `table-large`, `bench`, `chair-1`, `barrel`, `cabinet`, `candle-stick`; mirror (`ornate-mirror`, cut down to 1.2 m); forged washbasin |
| Herbalist's garden | `plant-1`, `plant-7`, `flower-3-group`, `bush-common-flowers`; forged herb rows and hanging bundles |
| Crossroads | Two ruts crossing, `cross-column`, one `dead-tree-*`, forged mandrake |
| Forge | Megakit open ground floor; `anvil-log`, `whetstone`, `bucket-metal`, `weapon-stand`, `workbench` |
| Church | Ruins: `wall`, `wall-arch-gothic`, `window-open-double`, `column-round`, `arch-gothic`, `doors-gothic-arch`; megakit roof. Tower: stacked uneven-brick walls with `roof-tower-round-tiles` and the `bell` from `quaternius-medieval-village` at ×1.3. Altar: `altar-stone` ×2 from the graveyard kit |
| Churchyard | `gravestone-*`, `iron-fence-*`, `cross-column`, repainted |
| Manor | Ruins: `wall-broken`, `wall-hole`, `wall-overgrown`, `bookcase-full`, `statue-stag`, `stairs`; `prop-vine*` |
| Barracks | Megakit timber with ruins stone base; `shield-wooden`, `crate-metal`, `weapon-stand` |
| Crypts | Ruins walls, `coffin` ×2.4, `candles-1`, `bones`, `trapdoor` |
| Plague Cave | Cliff and tunnel meshes generated by `tools/forge/forge_cave.py` (no cave kit fits), `chain-coil`, timber from megakit beams |
| Hunter's and madman's huts | Megakit `roof-wooden-*`, `floor-wood-*`; bones, pelts, traps |
| Forest | `pine-1…5`, `dead-tree-1…5`, `rock-medium-1…3`, `fern-1`, `grass-wispy-*`. Average one tree per 60 m², denser on slopes |
| Dream | The church kit upside down over a black water plane, no sky, one amber light. Scene `poi_dream`, placed 300 m below the village, freed on waking |

**Forged props**, because the library has no usable asset: washbasin, pillory, mandrake, herb rows, hanging bundles, hanging chains, brazier, each under 600 triangles. Hay is the graveyard kit's `hay-bale` ×1.6.

**Identity rule:** each place has one unmistakable landmark visible at 60 m, measured at dawn and by day; at night its light must carry that far: church tower, inn lantern pole, forge glow, herbalist's hanging bundles, manor gate stags, hut smoke.

## 8. Weapons and hand props

Source sizes vary wildly, so scale per row is fixed here. **Only the forge applies it:** forged files are already in metres, and no scene or resource scales them again. Metal is dark, pitted and slightly wet; edges catch light.

| Item | Library asset | Scale | Result |
|---|---|---:|---|
| Knife | `quaternius-medieval-weapons` `dagger` | 0.13 | 0.34 m |
| Throwing knife | `dagger-2` | 0.09 | 0.28 m |
| Pitchfork | `kenney-animated-characters-bundle` `accessory-pitchfork` | 0.42 | 1.69 m |
| Club | `quaternius-animated-knight` `club` | 0.28 | 0.79 m |
| Handaxe | `quaternius-medieval-weapons` `axe-small` | 0.175 | 0.52 m |
| Bow, arrow | `bow-wooden`, `arrow` | 0.28 | 1.52 m, 0.77 m |
| Crossbow | `kaykit-adventurers` `crossbow-2handed` | 0.60 | 0.86 m |
| Bolt | `arrow-crossbow` | 0.50 | 0.37 m |
| Arming sword | `quaternius-medieval-weapons` `sword` | 0.175 | 0.95 m |
| Falchion | `sword-2` | 0.165 | 0.88 m |
| War hammer | `hammer-small` | 0.175 | 0.76 m |
| Longsword | `claymore`, red blade replaced | 0.19 | 1.25 m |
| Halberd | `kaykit-fantasy-weapons` `halberd` | 0.78 | 2.14 m |
| Buckler, heater | `shield-round`, `shield-heater` | 0.25, 0.29 | 0.50 m, 0.74 m |
| Hand lantern | `kenney-graveyard-kit` `lantern-candle` | 0.85 | 0.33 m |
| Torch | `quaternius-fantasy-props-megakit` `torch-metal` | 1.0 | 0.65 m |
| Bear trap | `quaternius-modular-ruins` `bear-trap-open`, `-closed` | 0.45 | 0.64 m |
| Garlic, relic, bandage | No usable asset | – | Forge: simple meshes under 400 triangles |
| Staff and hand bell (watchman) | No usable asset | – | Forge: 1.7 m staff, 0.12 m bell |

## 9. Performance budget

**Target ◆:** 60 FPS (16.6 ms) at 1920 × 1080 on an RTX 2060 class PC (question Q6). The development machine is an RTX 4070 Laptop, which is faster, so a build passes there only at **8.5 ms or less of GPU time** ◆. That ratio is an assumption until someone measures on real target hardware.

| Resource | Limit in any frame |
|---|---|
| Triangles after LOD | 2.0 million |
| Draw calls | 2,500 |
| Animated characters and animals at full rate | 24 |
| Shadow-casting lights | Moon or sun plus 6 local lights |
| Decals in view | 200, pool of 256 |
| GPU particles | 20,000 |
| Texture memory | 2.5 GB |
| Game repository assets | 1.5 GB in total, 10 MB per file |

Fog is also a tool: beyond the visibility range in §2.2 nothing needs detail. Trees switch to LOD1 at 25 m, LOD2 at 60 m, and a billboard at 110 m. A `MultiMesh` has one level for all its instances, so vegetation is cut into 16 m cells (architecture.md §8.1).

## 10. Blood, fire and fog

- **Blood** stays on steel, clothes and cobbles until rain or washing removes it. GPU particle burst, then decals from the `kenney-splat-pack` shapes, repainted. Wet red for 120 s, then dried brown; erased by rain outdoors. On characters and weapons it is the `blood_amount` parameter.
- **Standard combat** maims: sprays, stains, stagger, torn cloth. **Ire** severs: limbs become physics bodies, stumps spray for 3 s. Children never sever, spray or leave close-up decals.
- **Fire:** `kenney-particle-pack` flames recoloured to amber, plus a light with noise flicker. Burning ground darkens and steams in rain.
- **Smoke, dust, breath in cold air:** `kenney-smoke-particles`, low opacity.
- **Fog:** Godot volumetric fog, with fog volumes in hollows, the cave mouth and the crypts.

## 11. Sound

**Silence is the default.** Wind, crows, the distant hammer, the bell. Music is rare and comes only from the Shadow.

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
| Wolf howl, goat, sheep, pig, hen, cow, bear | Synthesis will not convince. Needs CC0 recordings | **Human** (Q7). Until then: the wolf is the beast sounds of `artisticdude-rpg-sound-pack` over `auldhame` `dog`, pitched; the others are silent |
| Villager barks: greetings, warnings, pain, prayer | Needs recordings. Breaths and screams as placeholders | **Human** (Q7) |
| Whispers in the Dream | Breath samples, granular, reversed | Agent |

Everything is exported as 48 kHz `.ogg`, mono for anything placed in the world. Loudness: ambience −30 LUFS, voices −20, combat peaks at −6 dBFS.

## 12. Interface

- **Woodcut indicators:** white-on-ink linocut symbols, 1-colour, 64 px at 1080p, fading in over 0.2 s and out over 0.8 s. The library has no set that fits; draw them as SVG in `content_src/ui/`. Input glyphs from `kenney-input-prompts`, recoloured.
- **Journal:** warm parchment, brown ink, hand-drawn map of the valley that fills in. Illustrations in the style of 15th-century woodcuts.
- **Type:** one blackletter for titles only (UnifrakturCook) and one humanist serif for reading (EB Garamond). Both are under the Open Font License but come from outside the library, so they need the human's yes (Q9). Until then use Godot's built-in font. Body text at least 24 px at 1080p.
- **The Cede prompt** is the only red element in the interface.

## 13. Reviews by the human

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
