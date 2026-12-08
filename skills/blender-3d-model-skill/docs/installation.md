# Installation

This guide installs two independent pieces:

1. the Create 3D Model Agent Skill for Codex;
2. ahujasid/blender-mcp, which connects Codex to Blender.

## 1. Prerequisites

- Blender 3.0 or newer. This skill is specifically tested on Blender 5.2.0 LTS.
- Codex with local MCP server support.
- Python 3.10 or newer. Python 3.11 is recommended for the MCP server.
- The uv package manager and its uvx command.

Install uv by following the [official uv instructions](https://docs.astral.sh/uv/getting-started/installation/). On macOS with Homebrew:

~~~bash
brew install uv
~~~

Confirm the executable path:

~~~bash
which uvx
~~~

Keep that absolute path. Graphical applications on macOS, Windows, and Linux may not inherit the same PATH as a terminal.

## 2. Install the BlenderMCP add-on

1. Download addon.py from the [ahujasid/blender-mcp repository](https://github.com/ahujasid/blender-mcp).
2. Open Blender.
3. Open Edit > Preferences > Add-ons.
4. Choose Install from Disk and select addon.py.
5. Enable Interface: Blender MCP.
6. Return to the 3D View, press N if the sidebar is hidden, and open the BlenderMCP tab.
7. Leave optional external asset providers disabled unless you intentionally need them.
8. Start the connection.

When updating BlenderMCP, replace the old addon.py with the current upstream version and restart Blender.

## 3. Register BlenderMCP with Codex

Recommended local-only configuration:

~~~bash
codex mcp add \
  --env DISABLE_TELEMETRY=true \
  --env BLENDER_HOST=127.0.0.1 \
  --env BLENDER_PORT=9876 \
  --env UV_PYTHON_PREFERENCE=only-managed \
  blender -- uvx --python 3.11 blender-mcp
~~~

If Codex cannot find uvx, replace uvx with its absolute path. A common Apple Silicon Homebrew path is /opt/homebrew/bin/uvx, but use the result from which uvx on your machine.

The pinned Python version avoids common conflicts with conda, pyenv, asdf, or a system Python that lacks compatible wheels. If an earlier failed MCP environment is cached:

~~~bash
uv cache clean blender-mcp
uvx --refresh --python 3.11 blender-mcp
~~~

Do not manually run a second long-lived uvx blender-mcp process while Codex is configured to launch it. Only one MCP server instance should connect to the Blender add-on.

## 4. Install the Skill

### With Codex skill-installer

Ask Codex:

~~~text
Use $skill-installer to install:
https://github.com/CheshireJCat/blender-modeling-skill/tree/main/skills/create-3d-model
~~~

### Manual installation

~~~bash
git clone https://github.com/CheshireJCat/blender-modeling-skill.git
mkdir -p ~/.codex/skills
cp -R blender-modeling-skill/skills/create-3d-model ~/.codex/skills/
~~~

Start a new Codex task after installation or MCP configuration changes. Existing tasks may not discover newly registered tools or skills.

If upgrading from version 1.0.x, remove or archive the old `~/.codex/skills/blender-modeling` directory so Codex does not expose both the retired and current entry points.

## 5. Verify the connection

Open Blender, start BlenderMCP, then ask Codex:

~~~text
Use $create-3d-model to inspect the current Blender scene.
Do not modify anything. Report the Blender version and existing object names.
~~~

A healthy setup should expose scene inspection, object inspection, viewport screenshot, and Blender Python execution capabilities. The exact MCP tool namespace may vary; the skill discovers tools by capability instead of assuming a Claude-specific name.

## Updating

~~~bash
git -C blender-modeling-skill pull --ff-only
cp -R blender-modeling-skill/skills/create-3d-model ~/.codex/skills/
~~~

Replace the installed BlenderMCP addon.py separately when the upstream project releases an update.

## Uninstalling

Remove only the installed skill directory:

~~~bash
rm -r ~/.codex/skills/create-3d-model
~~~

Remove the MCP registration separately with the Codex MCP management command supported by your installed Codex version. Removing the skill does not remove BlenderMCP or the Blender add-on.
