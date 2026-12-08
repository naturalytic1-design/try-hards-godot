# Validation Record

## Scope

The repository's low-poly desk-lamp example validates the Skill's core scene-safety, progressive modeling, and visual acceptance workflow.

Blender acceptance date: 2026-07-29

Codex package static-validation date: 2026-07-31

Environment:

- macOS
- Blender 5.2.0 LTS
- ahujasid/blender-mcp
- Codex with the create-3d-model Skill

## Acceptance request

~~~text
Use $create-3d-model to create a low-poly desk lamp.
Inspect the current scene first and do not delete existing objects.
Capture and inspect screenshots after the blockout and final version.
~~~

## Evidence

### Scene safety

The scene was inspected before mutation. Existing Cube, Light, and Camera objects remained present and unchanged in scope.

### Blockout gate

Primary lamp forms were created in a task-specific collection. Scale, silhouette, orientation, relative proportions, and framing were inspected before refinement.

![Blockout checkpoint](../examples/assets/lamp-blockout.png)

Source checkpoint: [low-poly-desk-lamp-blockout.blend](../examples/low-poly-desk-lamp-blockout.blend)

### Final gate

The refined version added low-poly bevel language, materials, light emission, grounding, and a dedicated presentation view. The final image was inspected for recognizability, attachment relationships, clipping, shading, and framing.

![Final checkpoint](../examples/assets/lamp-final.png)

Source checkpoint: [low-poly-desk-lamp-final.blend](../examples/low-poly-desk-lamp-final.blend)

## What this validates

- scene inspection before writes;
- preservation of unrelated existing objects;
- semantic naming and task-specific organization;
- blockout before final refinement;
- actual image inspection at both required checkpoints;
- versioned Blender saves;
- Blender 5.x compatibility for the exercised modeling and rendering path.

The 2026-07-31 package checks additionally validate the `create-3d-model` metadata, all 29 routed modules, all 26 helper scripts, Markdown links, and the Codex interface metadata. Representative wireframe analysis, reference-manifest generation, and contact-sheet helpers were executed against the included images in ephemeral environments.

## What this does not validate

- production character sculpting or anatomy;
- engineering-grade CAD tolerances;
- every Blender import or export format;
- the new default GLB-plus-Blender-source delivery contract;
- every optional BlenderMCP asset provider;
- remote-host security;
- all future Blender or BlenderMCP releases.

Repeat the acceptance flow after material changes to Blender, BlenderMCP, the Skill workflow, or its version-sensitive references.
