# Kho Lon (ไก่คอล่อน), starter chicken, Common layer

Look: bare pink neck, round fluffy brown body, sleepy friendly eyes. Chubby (ป้อมๆ), cute, anime/chibi
toy quality. NOT low poly: smooth shading, soft rounded forms, clean silhouettes. Later goes to
Roblox (not now), so everything must survive FBX: real geometry, bones, one baked texture. No hair
particles, no shape keys, no procedural-only look, no geometry nodes left unapplied.

2D style reference (same role, not the same breed): ../../../Chick-Anime-Roblox/public/images/assets/chicken-layer.png
Take its appeal: big glossy eyes, blush, scalloped layered feathers, soft shapes, fan tail. Our breed
differs: bare pink neck, half-lowered sleepy lids.

## Space
Metres, Z up, faces **-Y**, character's left = **+X** (suffix `_L`), ground z=0, transforms applied, origins at world 0.
All objects symmetric across X=0 except tiny feather variation.

| Part | Centre (x,y,z) | Radii / size |
|---|---|---|
| Body (egg, wider at bottom) | 0, 0.05, 0.70 | 0.68, 0.70, 0.56 |
| Neck (bare, short, chubby) | 0,-0.18,1.10 → 0,-0.24,1.48 | r 0.27 → 0.25; visible band z≈1.22–1.42 |
| Head | 0,-0.26,1.78 | 0.47, 0.44, 0.42 |
| Eyes | ±0.21,-0.60,1.80 | ~0.13 wide, 0.16 tall, set into the head |
| Beak | 0,-0.70,1.68 | short, rounded, ~0.2 wide |
| Comb | 0,-0.24,2.16→2.42 | 3 plump rounded lobes |
| Wing_L root (shoulder) | 0.58,-0.05,0.92 | hangs back/down to about 0.72,0.42,0.62 |
| Tail base | 0,0.62,0.95 | fan rising to about 0,1.05,1.45 |
| Hip_L / ankle_L / foot_L | 0.24,0.02,0.32 / 0.24,0.04,0.09 / 0.24,-0.05,0 | stubby, thick legs |

Small deviations for appeal are fine; joints (rows with "root", "base", hip, ankle) stay put.

## Objects (exact names; parts modules return a list of these)
- parts_body.py: `KL_Body` (body + feather ruff framing the neck base + scallop feathers), `KL_Neck`,
  `KL_Wing_L`, `KL_Wing_R`, `KL_Tail`. Budget 9k tris.
- parts_head.py: `KL_Head` (with cheek blush, feather tuft/cap), `KL_Eye_L/R` (eyeball, iris, highlights),
  `KL_Lid_L/R` (upper lid shell, half closed at rest; closes by rotating about X through the eye centre),
  `KL_BeakUpper`, `KL_BeakLower` (hinge at 0,-0.60,1.66; mouth interior + tongue on the lower),
  `KL_Comb`, `KL_Wattle`. Budget 6k tris.
- parts_legs.py: `KL_Leg_L/R` (thigh fluff + shank), `KL_Foot_L/R` (3 front toes, 1 back, rounded). Budget 3k.

Modifiers are applied. No non-manifold junk, no loose verts, consistent normals, no z-fighting.
Total <= 20k tris.

## Colour contract
Every mesh has a POINT, FLOAT_COLOR attribute `Col` holding its complete colour, LINEAR values
(use `common.hexcol`). Parts authors paint gradients and feather tip lightening here. Use `common.assign(ob, "Feather")`
with one of: Feather, Skin, Comb, Beak, Eye (these only vary roughness/subsurface/coat; colour is from Col).
Palette (common.PAL): warm brown body, darker brown tail/wing tips, honey-cream belly and feather tips,
soft pink neck, coral-red comb, honey-yellow beak and feet, very dark brown eyes.
finish.py bakes Col into one texture.

## Bones (rig.py)
Root > Body > Neck > Head > {Comb, Beak (jaw), Wattle, Lid_L/R}; Body > {Wing_L/R > WingTip_L/R, Tail};
Root > Leg_L/R > Foot_L/R (feet stay planted while Body squashes). At most 4 influences per vertex.
Armature object `KL_Rig`. Keyed at 30 fps, one Action each, loops seamless:
Idle (loop ~3 s, breathing, sleepy blink), Walk (loop ~0.8 s, waddle in place), Eat (loop, pecks the ground),
LayEgg (one-shot: crouch, wiggle, push, proud pop), Happy (one-shot: hop + flap), Sleep (loop, eyes shut, sat down).

## Files and running
Each person edits ONLY their own files. build.py falls back to a blockout for a parts module that is
missing or crashes, and prints the traceback, so you can always run it.

    "/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python-exit-code 1 -P build.py -- --who NAME [--only body,head,legs] [--rig] [--finish] [--views front,side,back,34,face] [--res 700] [--anim Walk --frames 8] [--save]

Images go to `out/NAME/`. `--anim` renders a contact sheet of the action. `--save` writes out/NAME/kho_lon.blend.
Never use the Blender MCP tools: the live Blender holds the user's unsaved farm work.
Never import into Roblox, never git commit.

## CHANGE 2 (client request, overrides everything above, including the art review): head sits directly on the body
The client wants no neck column: the head joins the body directly, one snug chubby snowman/dumpling silhouette.
- The whole head assembly (head, eyes, lids, beak, comb, wattle) moves straight DOWN by 0.20: head centre z 1.58,
  eye pivot z 1.60, jaw pivot z 1.46. Shape and size unchanged. Head bottom (z≈1.16) nests into the body top.
- Breed identity stays as a soft pink bare-skin roll peeking out between chin and ruff: about 3-4 cm visible at the
  front, less at the sides, never a column. No gap or dark slit between head and body.
- KL_Neck stays as a hidden plug from inside the body to inside the head (z≈0.95 to 1.40), so that when the head
  stretches out in Eat or lifts in an animation, bare pink neck shows and never a hole.
- KL_Body: the ruff becomes a wide low collar cradling the head base (head radius is 0.47), no feathers poking through
  the cheeks. The body top may be reshaped to receive the head. Shoulder and tail joints stay put.
- KL_Head: the honey cap petals at the head's base are removed or tucked so they do not fight with the ruff.
- Rig: Neck bone 0,-0.18,1.00 -> Head bone 0,-0.24,1.24. In Eat, reach the ground with more body pitch plus neck
  extension by translation. Head turns and nods stay clear of the ruff.
