# Security Policy

## Supported versions

Security fixes are applied to the latest version on the main branch. Pin a commit or release when reproducibility is important.

## Threat model

BlenderMCP exposes an execute_blender_code capability that can run arbitrary Python in the Blender process. That code may access Blender data and any files, network resources, or subprocess capabilities available to Blender.

The Skill reduces accidental damage through workflow rules, but it is not a security sandbox.

## Safe operating practices

- Save a versioned Blender checkpoint before MCP-driven changes.
- Review downloaded or user-supplied Python before execution.
- Never enable global script auto-execution as a workaround.
- Bind the Blender socket to 127.0.0.1 unless remote access is intentionally secured.
- Do not expose port 9876 directly to an untrusted network.
- Keep DISABLE_TELEMETRY=true when complete telemetry opt-out is required.
- Leave Poly Haven, Sketchfab, Hyper3D, Hunyuan3D, and other external providers disabled unless explicitly needed.
- Treat API keys, paid generation, and external downloads as separate opt-in actions.
- Work on copies of valuable production scenes.
- Scope edits to named objects and collections.

## Reporting a vulnerability

Do not open a public issue for a vulnerability that could cause code execution, credential disclosure, or destructive file access. Use GitHub's private vulnerability reporting feature for this repository.

Include:

- affected commit or release;
- operating system, Blender version, Codex version, and BlenderMCP version;
- minimal reproduction steps;
- expected and observed behavior;
- impact and suggested mitigation, if known.

For vulnerabilities in BlenderMCP itself, report them to [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp). For Blender vulnerabilities, follow the Blender Foundation's security process.
