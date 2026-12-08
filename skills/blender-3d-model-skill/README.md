# Create 3D Model Skill for Codex

[简体中文](README.zh-CN.md)

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Blender](https://img.shields.io/badge/tested-Blender%205.2-E87D0D?logo=blender&logoColor=white)
![Codex](https://img.shields.io/badge/Codex-Agent%20Skill-111827)

A Codex-native Agent Skill for creating and refining portable 3D models from text, reference images, wireframes, orthographic views, texture packs, and existing assets through [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp).

Blender is the production backend and editable source environment, not the product definition. When the user does not specify a target format, the skill exports a portable `.glb` as the primary artifact and saves a versioned `.blend` as the engineering source.

The skill retains the complete 30-part capability stack adapted from [RobLe3/cc-blender-skill](https://github.com/RobLe3/cc-blender-skill): one Codex entry point, 29 on-demand domain modules, 26 image-analysis and validation helpers, explicit scene-safety rules, Blender 5.x compatibility guidance, progressive checkpoints, and image-based acceptance criteria.

## Visual validation in practice

The included low-poly desk-lamp example was built in an existing Blender scene. The original Cube, Light, and Camera were preserved.

| Blockout checkpoint | Final checkpoint |
| --- | --- |
| ![Low-poly lamp blockout](examples/assets/lamp-blockout.png) | ![Low-poly lamp final](examples/assets/lamp-final.png) |

The corresponding Blender engineering files are included under [examples](examples/). This sample validates scene safety and visual iteration; it is not the portable-export validation fixture.

## What the skill enforces

- Inspect the current scene before any mutation.
- Treat all existing objects and datablocks as user-owned.
- Establish scale, axes, naming, object boundaries, and modifier strategy first.
- Build a blockout before detail work.
- Capture and inspect a blockout image before refinement.
- Make deterministic, retryable Blender Python changes in small chunks.
- Verify topology, transforms, modifiers, and accidental duplicates.
- Capture and inspect a final viewport or render before claiming visual completion.
- Save versioned checkpoints and avoid overwriting the original scene.
- Accept text, image, multiview, wireframe, template, texture, and existing-asset inputs.
- Deliver the requested portable format first, with `.blend` treated as editable source.
- Link verified outputs with absolute Codex file references for quick opening.

## Requirements

- Codex with local MCP server support
- Blender with the BlenderMCP add-on installed and connected
- [uv](https://docs.astral.sh/uv/) and Python 3.11 for the recommended MCP launch command
- [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp)

The repository example was validated with Blender 5.2.0 LTS on macOS.

## Install

Ask Codex to install the skill from:

~~~text
Use $skill-installer to install:
https://github.com/CheshireJCat/blender-modeling-skill/tree/main/skills/create-3d-model
~~~

Or install manually:

~~~bash
git clone https://github.com/CheshireJCat/blender-modeling-skill.git
mkdir -p ~/.codex/skills
cp -R blender-modeling-skill/skills/create-3d-model ~/.codex/skills/
~~~

Then start a new Codex task so the skill is rediscovered.

See [Installation](docs/installation.md) for the complete setup, including the Blender add-on and MCP registration.

## Quick start

1. Open Blender.
2. In the 3D View sidebar, open the BlenderMCP tab and start the connection.
3. Start a new Codex task.
4. Invoke the skill explicitly:

~~~text
Use $create-3d-model to create a low-poly desk lamp from my description.
Inspect the current scene first and do not delete existing objects.
Capture and inspect screenshots after the blockout and final version.
Export a GLB and preserve a versioned Blender source.
~~~

More patterns are available in [Usage](docs/usage.md), [Workflow](docs/workflow.md), and [Troubleshooting](docs/troubleshooting.md).

## Recommended Codex MCP registration

~~~bash
codex mcp add \
  --env DISABLE_TELEMETRY=true \
  --env BLENDER_HOST=127.0.0.1 \
  --env BLENDER_PORT=9876 \
  --env UV_PYTHON_PREFERENCE=only-managed \
  blender -- uvx --python 3.11 blender-mcp
~~~

If Codex is launched from a graphical app and cannot find uvx, replace uvx with the absolute path returned by which uvx. Fully restart Codex after changing MCP configuration.

## Repository layout

~~~text
skills/create-3d-model/   Installable Codex Agent Skill and routed modules
docs/                      Setup, workflow, security, and troubleshooting
examples/                  Visually validated sample and Blender files
scripts/                   Repository validation utilities
.github/                   CI and contribution templates
~~~

## Security

BlenderMCP can execute arbitrary Python inside Blender. Save first, review unfamiliar scripts, bind the Blender socket to localhost unless remote access is intentionally secured, and keep optional asset services disabled unless they are required. This repository disables BlenderMCP telemetry in its recommended command.

Read [SECURITY.md](SECURITY.md) before using the skill on valuable scenes or with third-party code.

## Project status

The included example validates the shared scene-safety and visual-acceptance flow below. The rebuilt Codex package passes structural, metadata, link, module-count, and helper-script checks; the new default GLB export contract still needs a fresh Blender acceptance run before release.

1. Inspect an existing Blender scene.
2. Preserve unrelated objects.
3. Produce and inspect a blockout checkpoint.
4. Refine the model.
5. Produce and inspect a final checkpoint.
6. Save a versioned Blender source and validate the requested export.

See [Validation record](docs/validation.md) for the evidence and exact limits.

## Contributing

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for the validation commands and contribution boundaries.

## Attribution and license

The skill is adapted from RobLe3/cc-blender-skill at commit 11016c9a5847897491dde935c346571bd7548e3d under the MIT License. See [NOTICE](NOTICE) and the skill's [upstream provenance](skills/create-3d-model/references/upstream.md).

This repository is released under the [MIT License](LICENSE).
