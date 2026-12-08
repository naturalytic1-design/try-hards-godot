# Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and releases use semantic versioning.

## Unreleased

### Changed

- Renamed the installable Codex entry point from `blender-modeling` to `create-3d-model`.
- Expanded inputs from Blender-centric prompts to text, images, wireframes, multiview references, templates, textures, and existing assets.
- Made a portable 3D model the default primary deliverable, with `.blend` retained as the editable engineering source.
- Restored the complete 30-part upstream capability stack as one top-level skill plus 29 on-demand reference modules and 26 helper scripts.
- Added Codex-native MCP discovery, local image inspection, and quick-open absolute artifact links.

## 1.0.1 - 2026-07-29

### Changed

- Added the standard MIT license field to Skill metadata for public Agent Skills directory compatibility.
- Published through the GitHub CLI Agent Skills release workflow.

## 1.0.0 - 2026-07-29

### Added

- Codex-native blender-modeling Agent Skill.
- Scene inspection and user-data protection rules.
- Progressive blockout and final visual acceptance gates.
- Blender Python execution and hard-surface modeling patterns.
- Blender 5.x compatibility guidance.
- Security boundaries for arbitrary Python, telemetry, external assets, and paid services.
- English and Simplified Chinese documentation.
- A visually validated low-poly desk-lamp example with versioned Blender files.
- Repository validation script and GitHub Actions workflow.

### Attribution

- Adapted modeling workflow knowledge from RobLe3/cc-blender-skill at commit 11016c9a5847897491dde935c346571bd7548e3d under the MIT License.
