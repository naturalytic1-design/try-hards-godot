# Modeling and Visual Acceptance Workflow

The skill separates modeling into evidence gates. This prevents a structurally valid script result from being mistaken for a visually acceptable model.

## Gate 1: establish the target

Record the subject, style, use, dimensions, output formats, quality bar, and reference limitations. Define reversible defaults for unspecified details.

Exit evidence:

- target dimensions or scale convention;
- intended object boundaries;
- stated assumptions for occluded or unknown geometry.

## Gate 2: inspect the current scene

Call scene inspection before any write. Inspect relevant existing objects and obtain a viewport image.

Exit evidence:

- Blender version;
- existing object and collection names;
- relevant transforms, dimensions, and render state;
- a clear statement of what may and may not change.

Existing objects are user data. A default-looking Cube, Light, or Camera is not disposable unless the user says so.

## Gate 3: plan

Choose:

- meters or the requested unit system;
- Z-up orientation and local long, broad, and thin axes;
- origin placement;
- GEO-, MAT-, LGT-, CAM-, COL-, or ARM- names;
- primitive and topology strategy;
- modifier order;
- inspection views;
- versioned checkpoint paths.

Exit evidence: a concise plan that can be implemented in small Blender Python chunks.

## Gate 4: blockout

Create only the primary forms needed to establish scale, proportion, and silhouette. Avoid presentation detail that makes proportion mistakes harder to see.

Exit evidence:

- named blockout objects with dimensions and bounds;
- no accidental duplicates;
- a captured and actually inspected blockout screenshot;
- corrected scale, orientation, framing, and silhouette.

Do not advance because the screenshot file exists. The image itself must be inspected.

## Gate 5: controlled refinement

Refine primary forms, secondary forms, joints, bevel language, topology, materials, and presentation in meaningful chunks.

Each Blender Python execution should:

- re-import its own modules;
- retrieve persistent objects by stable names;
- explicitly establish mode, active object, and selection where needed;
- be idempotent when practical;
- print compact evidence such as changed names, counts, bounds, and paths;
- avoid unrelated objects.

After a timeout, correct and retry only the failed chunk.

## Gate 6: structural and visual QA

Structural QA checks names, transforms, hierarchy, dimensions, topology, normals, modifiers, duplicates, and export constraints.

Visual QA checks silhouette, proportion, camera, visible seams, intersections, z-fighting, bevel readability, shading, materials, and lighting. Compare the final view against the request and references.

When a mismatch is found:

1. Name the largest visible mismatch.
2. Classify it as geometry, proportion, topology, camera, lighting, material, or technical state.
3. Change the smallest set of variables that can correct it.
4. Re-capture the same view.
5. Compare before and after.

Exit evidence:

- final viewport or render inspected;
- no obvious technical artifacts;
- remaining limitations stated honestly.

If image inspection is impossible, report structurally verified, visually unverified.

## Gate 7: save, export, and hand off

Save a versioned Blender source without overwriting the original. Export the user's requested primary format; when none is specified, export a single-file GLB. Verify each artifact exists, is non-empty, and is importable when practical.

The handoff should report:

- created and changed object names;
- important dimensions and topology;
- blockout and final images inspected;
- a primary portable model link followed by the versioned Blender source link;
- optional preview and output-directory links using absolute Codex file targets;
- assumptions and unresolved limitations.
