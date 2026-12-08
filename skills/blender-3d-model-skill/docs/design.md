# Design Notes

## Why this is a Codex-native Skill

The installable Skill uses the Agent Skills directory contract:

~~~text
skills/create-3d-model/
  SKILL.md
  agents/openai.yaml
  references/codex-integration.md
  references/capability-map.md
  references/core/
  references/modules/<29 modules>/
~~~

SKILL.md contains only the standard `name` and `description` frontmatter, followed by the routing and execution workflow. Interface metadata lives in `agents/openai.yaml`. Detailed domain knowledge is loaded progressively from the capability map and routed modules.

Claude-specific slash commands, agent names, and hard-coded top-level tool namespaces are intentionally absent. Vendored module frontmatter is treated as reference provenance rather than Codex runtime metadata.

## Output-oriented naming

The entry point is named `create-3d-model` because input may be text, images, wireframes, textures, or an existing asset, while the normal product is a portable 3D model. Blender remains an implementation detail and editable source environment. The default handoff is `.glb` first and a versioned `.blend` source second.

## MCP capability discovery

MCP clients may expose tools under different namespaces. The Skill identifies the capabilities it needs:

- scene inspection;
- object inspection;
- viewport screenshots;
- Blender Python execution.

It does not assume a provider prefix or a Claude-specific integration shape.

## Separation of evidence

The design separates three kinds of evidence:

| Evidence | What it proves | What it does not prove |
| --- | --- | --- |
| Tool success | A command returned without an exception | Geometry is correct or visually acceptable |
| Structural checks | Names, bounds, transforms, topology, and modifiers are coherent | The model looks right |
| Inspected images | Visible silhouette, proportions, shading, and framing meet the request | Hidden topology or export behavior is correct |

Completion requires the evidence relevant to the requested deliverable.

## Safety defaults

The open Blender scene is treated as user data. This leads to four defaults:

1. inspect before mutation;
2. preserve existing objects and datablocks;
3. scope writes to stable names and task-specific collections;
4. save versioned checkpoints.

External services, telemetry, credentials, paid generation, downloaded scripts, and scene-wide destructive operations require explicit intent.

## Why references are separate

The main Skill stays concise enough to load for modeling requests. Detailed knowledge is routed to:

- `capability-map.md` for choosing among all 29 modules;
- `codex-integration.md` for tool discovery and artifact handoff;
- compact Codex references for modeling, visual validation, and Blender 5.x compatibility;
- the selected `references/modules/<name>/SKILL.md` for specialized execution.

This keeps routine context small while preserving the full upstream capability stack when it becomes relevant.
