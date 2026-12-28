# Jump drive arrival, graphic 21006

Abaddon and Dominix use the same ship effect. GrassRootAI's Serenity data maps
`effects.JumpDriveIn` to graphic **21006**, `res:/fisfx/jump/cyno_jump/cyno_jump_in.red`.
The installed graph is `Cyno_JumpIN` in the corresponding `.black` file. The same
lookup resolves `effects.JumpIn` to 21025 (gate), `effects.JumpDriveInBO` to 21039
(black ops) and `effects.MicroJumpDriveJump` to 21229 (micro jump drive).

## Reading the original

All source paths below are relative to the local EVE resource workspace (`grassroot_dir` in `tools/pipeline/paths.local.json`). The Godot
scene uses local resources only.

- In `resource/research/eve-client/serenity-24.01.3557205/batches/`,
  `singleplayer-location-transitions-20261110/source/eve__client__script__environment__effects__Jump.py`
  delegates `JumpDriveIn.Start` to `ShipEffect.Start`. The latter plays the first
  curve set in `ordinary-warp-tunnel-20261204/source/eve__client__script__environment__effects__GenericEffect.py`.
- The effect and graphic lookups follow `src/Game/OriginalEffectClassification.h`,
  `src/Game/OriginalMicroJumpEffects.cpp` (graphic ID field at record + 64),
  `include/System/NativeCFSD.h` and `src/SpaceV2/Resources/OriginalGraphicSource.cpp`.
- `tools/space-assets/black-reader.mjs` and the child, controller, scene, lensflare
  and audio Black schemas yielded the transforms, parameters, PLAY keys and
  bindings. `tools/space-assets/vendor/gr2/reader.js` yielded the mesh data.
  `tools/space-assets/effect-v15.mjs` exposed the DX11 Main passes for inspection.
- The port follows `src/SpaceV2/Scene/Native/Curves/Tr2CurveScalar.cpp` for linear
  and Hermite interpolation, `src/SpaceV2/Render/Native/Scene/Tr2Transform.cpp`
  for camera alignment and billboards, and `src/SpaceV2/Render/OriginalRenderStates.cpp`
  for additive RGB blending.

## Asset mapping

The two indices are `resource/eve-assets/serenity/resfileindex.txt` and
`resource/eve-assets/serenity/resfileindex_Windows.txt`. The four logical
`graphics/effect/managed/space/specialfx/*.fx` names resolve to compiled DX11
high-quality variants. The table gives the exact local file for each input.

| Source URI | File under `resource/eve-assets/ResFiles/` | Godot file or role |
| --- | --- | --- |
| `res:/staticdata/effects.fsdbinary` | `2b/2b63be355bddf90f_4f0f6fe13a57db3de17d0916a994bfc7` | `effect lookup` |
| `res:/staticdata/graphicIDs.fsdbinary` | `93/93b769c4ef6215a9_99addb565502c36614818cd14eaba7a6` | `graphic lookup` |
| `res:/fisfx/jump/cyno_jump/cyno_jump_in.black` | `33/33406e1f781a92f8_f4c873002f1e7f11f589c837d3146042` | `arrival.gd, curves.gd` |
| `res:/graphics/generic/vortex/wormhole.gr2` | `a3/a341e4fa5a281a29_d00f9372ccefbcd598014ad4225adaeb` | `wormhole.res` |
| `res:/graphics/effect.dx11/managed/space/specialfx/distortionfx.sm_hi` | `04/0489f9a5d4193990_aad0ab40a27f3793d247c636a04bce60` | `reflection.gdshader` |
| `res:/texture/sprite/wormholegradient.dds` | `54/5455dc2b4b1bb5c8_d4714147e60073db660ebf5e374949e4` | `wormholegradient.res` |
| `res:/texture/sprite/warptunnel3_n.dds` | `2b/2b8237c2d510ccd7_13b62a265ffb95617b89f85e50c2ebd0` | `warptunnel3_n.res` |
| `res:/graphics/effect.dx11/managed/space/specialfx/ubershader.sm_hi` | `cf/cf1d68cfe0441e80_99c8d36f338d2cb5ec759ecebd715736` | `../jump_in.gdshader` |
| `res:/texture/fx/lightnings/fx_electro_04a.dds` | `e2/e231cd029d2ff851_2dee7c3b97ccdc8545ec1fcfed77c4a6` | `fx_electro_04a.res` |
| `res:/texture/sprite/photonsmartbomb.dds` | `a9/a97a8b043ab66462_35ba9a629b36b885c837d6cb352b582e` | `photonsmartbomb.res` |
| `res:/graphics/generic/unit_plane.gr2` | `52/52ec9dd1a9e34e44_238fdf7d1f76dfc7812f22e5aea40135` | `QuadMesh` |
| `res:/graphics/effect.dx11/managed/space/specialfx/texturecolor.sm_hi` | `e2/e21d9aa86b6f04ed_720a2f9ce6e2feb11e2dadde188c10b3` | `glow.gdshader` |
| `res:/texture/particle/whiteglobe.dds` | `4e/4e8d88cbbd1c158e_efb491aa3795f5efb5e32710e3b433aa` | `whiteglobe.res` |
| `res:/texture/particle/whitesharphifi.dds` | `78/7885e461ef18f047_50e169366e84a74332002cc5bfd1168d` | `whitesharphifi.res` |
| `res:/graphics/generic/vortex/cone2_fixeduvs_z.gr2` | `5d/5ddc3e23a591eacb_d659db66d5424d66a1a5df30efc3750f` | `cone2_fixeduvs_z.res` |
| `res:/texture/fx/lightnings/lightning_09.dds` | `ae/aebe27cb6c66ae5e_ea035a4a52d1653cde419b8002a2e64c` | `lightning_09.res` |
| `res:/texture/sprite/gradient_02.dds` | `e0/e0799db1a1f44fca_cb16068977edc103639c6a8a4111a6e1` | `gradient_02.res` |
| `res:/graphics/effect.dx11/managed/space/specialfx/ubershaderdistortion.sm_hi` | `b6/b69be94d904c0705_a03738d5a7cb3f872c80864735901efa` | `distortion.gdshader` |
| `res:/texture/sprite/warptunnel2_n.dds` | `c8/c804bfe3206179f2_41a6a1429c31e81fe061e470e4359c5a` | `warptunnel2_n.res` |

The two ArrayMeshes keep the original positions, UVs, normals, tangent handedness
and indices (815 vertices / 1,450 triangles and 460 / 760). Godot's unit quad
matches the four plane vertices and UVs. The nine ImageTextures preserve the
DDS mip chains. Eight use the original DXT5 blocks. The uncompressed sharp
glow uses RGBA byte order in Godot.

## Preview adaptations

- `../batch_field.gd` maps the 1.8 s buildup onto the 0.6 s before the existing
  hull arrival. From collapse onward PLAY runs at native speed. The blast
  reaches zero at 2.4 s and the last visible glow ends at 2.42076 s. The
  material clock uses PLAY time and the two random offsets use their serialized
  values to make scrubbing deterministic.
- One hull length spans 12 source units. The camera-facing group keeps the
  0.3 × 1.4 parent scale, while the horizontal blast keeps its 1.5 scale.
  The cone's zero Z scale is applied to vertices so its transform stays invertible.
  Two-sided materials cover the paired original and reversed areas.
- The source ball samples the scene's `EnvMap1`. The preview uses the project's
  `res://assets/backgrounds/caldari-c06-starfield.webp` panorama and adds the
  masked reflection. The native blast writes offsets into a separate distortion
  target. Godot's opaque screen copy omits the transparent board layers, so
  the port adds only positive changes from displaced samples, rejecting opaque
  hulls at both sample positions. No pass replaces or darkens the board.
