# Sky panorama fallback (gs-sky-dec22, off 968db30)

## Question
`graphics_aaa.gd` was said to use a panorama, yet Dry Dock renders
showed a flat gradient. Is the real in-game map on the panorama, or
does the capture probe differ?

## Answer: wiring was shared; the import cache was not
- There is no `PanoramaSkyMaterial` in the tree. The sky is a
  `ShaderMaterial` (`shaders/late_afternoon_sky.gdshader`) sampling
  the CC0 Kloofendal EXR panorama (`assets/sky/`) as its `pano`
  uniform, graded, with a gradient under it.
- Real game: `main.gd._build_environment()` adds
  `GraphicsAAA.make_world_environment()` once; `_apply_map()` only
  rebuilds the arena, so Dry Dock inherits the same environment.
  Captures (`tools/map2_capture.gd`, `tools/sky_probe_capture.gd`)
  call the same function. No probe/game sky divergence in code.
- The divergence was the tree: `.godot/` is gitignored, so every
  fresh worktree has no imported sky cache. `load(SKY_HDRI)` then
  returns null and the shader silently ran gradient-only
  (`use_pano = 0`) — the flat gradient. Reproduced in this fresh
  worktree before the fix: `test/test_graphics_aaa.gd` fails=2
  (exactly the two pano checks), probe west view viewed: flat
  gradient, zero clouds (`out/sky/skybefore-freshwt-west.jpg`).
  Trees with the cache (main-sync, exported pack) show clouds.

## Fix (`scripts/graphics_aaa.gd` only)
`_sky_panorama()`: imported texture first (exported/--import trees,
compressed HDR as before); if that load is null, decode the raw
source EXR via `Image.load_from_file` + mipmaps (same photo,
capture-tree-only cost, cached in a static). Gradient-only is now
last resort and `push_warning`s loudly, as does the raw-EXR path,
so a degraded sky can never again pass as a real render.
No shader/grade change, no ground-wave files touched, no yellow.

## Verification (viewed)
- Fresh worktree, zero sky cache: test 15/15 PASS, fails=0, with
  the raw-EXR warning printed.
- Probe after (`out/sky/skyafter-freshwt-{west,east}.jpg`): clouds
  back in both directions, peach sun glow west, horizon melts to
  haze. Honest sky score 6.5/10: real clouds, but puffy and the
  anti-sun zenith is grey-slate — grade issue, not wiring.
- Dry Dock in-map (`tools/map2_capture.tscn -- 1 gs-sky`, imported
  cache copied from main-sync for arena assets; 7 views 1600x900):
  overview/spawn_east/roof viewed — panorama clouds present in
  every sky region, no flat gradient, no yellow. In-map sky ~7/10;
  overview horizon band still reads flat beige (shader horizon
  melt + fog), left for the grade/shade wave.
- llvmpipe captures only, no phone run. Exported path unchanged:
  the imported texture loads first, raw EXR is never reached.
