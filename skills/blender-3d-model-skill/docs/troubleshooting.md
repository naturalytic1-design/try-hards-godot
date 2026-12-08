# Troubleshooting

## The Blender MCP tools are missing

Symptoms:

- Codex cannot inspect the scene;
- no Blender tool names are available;
- the Skill says the MCP server is unavailable.

Checks:

1. Confirm Blender is open.
2. In Blender's 3D View sidebar, open BlenderMCP and start the connection.
3. Confirm the Codex MCP registration exists.
4. Fully restart Codex after adding or changing the MCP server.
5. Start a new Codex task.

Existing tasks may retain the tool inventory from when they were created.

## spawn uvx ENOENT

Graphical applications may not inherit the terminal PATH.

~~~bash
which uvx
~~~

Use the returned absolute path in the Codex MCP registration, then fully restart Codex.

## Python or dependency conflicts

Pin Python 3.11 and prefer a uv-managed interpreter:

~~~bash
codex mcp add \
  --env UV_PYTHON_PREFERENCE=only-managed \
  blender -- uvx --python 3.11 blender-mcp
~~~

If a broken environment is cached:

~~~bash
uv cache clean blender-mcp
uvx --refresh --python 3.11 blender-mcp
~~~

## Connection refused on port 9876

- Start the Blender add-on connection before the first tool call.
- Confirm BLENDER_HOST is 127.0.0.1 and BLENDER_PORT is 9876 on the same machine.
- Do not start multiple MCP server instances for one Blender add-on.
- Check whether another process is already using the port.
- Restart both Blender and Codex if a stale socket remains.

## The first request times out

The first request may include environment creation or package startup. Retry a read-only scene inspection once. For later modeling timeouts, split the operation into smaller chunks and retry only the failed chunk.

## Code works in Blender 4.x but fails in Blender 5.x

Read the skill's [Blender 5.x compatibility notes](../skills/create-3d-model/references/blender-5-compat.md). Common causes include removed auto-smooth properties, layered Action data, changed render engine identifiers, shader socket lookup, or version-sensitive import and export operators.

Probe the running Blender version instead of guessing:

~~~python
import bpy
print(bpy.app.version_string)
~~~

## Repeated runs create duplicate objects

Use stable semantic names and retrieve an existing object before creating it. Each Blender Python call has a fresh Python namespace, so local variables from previous calls do not persist.

## A screenshot exists but the result is wrong

File existence is not visual validation. Open and inspect the actual image. Compare blockout and final views at consistent framing, identify the largest visible mismatch, correct the upstream cause, and recapture.

## Dark faces, seams, or shading artifacts

Check:

- inverted normals;
- duplicate vertices or internal faces;
- coplanar contacts and z-fighting;
- unapplied scale assumptions in bevels;
- boolean cutter quality;
- inappropriate subdivision;
- missing material or insufficient light.

Do not hide geometry or normal problems with darker lighting.

## Telemetry or external downloads are unwanted

Use DISABLE_TELEMETRY=true in the MCP registration. Leave Poly Haven, Sketchfab, Hyper3D, Hunyuan3D, and other optional providers disabled unless explicitly required.

## Codex cannot save to the requested path

Use an absolute path writable by the current process. Save a new version instead of overwriting the original. Verify the file exists and is non-empty after saving.
