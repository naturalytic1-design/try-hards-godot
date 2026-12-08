# Contributing

Contributions that improve modeling guidance, scene safety, Blender compatibility, visual validation, documentation, or reproducible examples are welcome.

## Development setup

~~~bash
git clone https://github.com/CheshireJCat/blender-modeling-skill.git
cd blender-modeling-skill
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements-dev.txt
~~~

## Design constraints

- Keep SKILL.md focused on routing and the required workflow.
- Put detailed modeling knowledge in routed reference modules and keep the capability map current.
- Keep top-level YAML frontmatter limited to the standard `name` and `description` fields.
- Keep the 29 routed modules inside this one installable skill; do not register them as additional top-level Codex skills.
- Do not add Claude-specific slash commands, tool namespaces, or settings.
- Match Blender MCP tools by capability, not a hard-coded provider prefix.
- Preserve existing scene data by default.
- Require inspected image evidence for visual completion.
- Keep external downloads, telemetry, credentials, and paid generation opt-in.
- Preserve upstream attribution and MIT notices.

## Validation

Run both validators before opening a pull request:

~~~bash
python scripts/validate_skill.py
python /path/to/skill-creator/scripts/quick_validate.py skills/create-3d-model
~~~

For workflow changes, also run a representative Blender acceptance task:

1. Start with at least one unrelated object in the scene.
2. Inspect before mutation.
3. Build a recognizable blockout.
4. Capture and inspect a blockout image.
5. Refine the model.
6. Capture and inspect a final image.
7. Confirm unrelated objects remain.
8. Save a versioned Blender source and validate the primary portable export.

Update docs/validation.md when the tested environment or evidence changes.

## Pull requests

Keep changes focused. Explain:

- the behavior or knowledge changed;
- why the change belongs in the Skill or a reference;
- static validation results;
- Blender and BlenderMCP versions used for visual testing;
- screenshots or renders for any modeling or presentation change.

Do not commit credentials, private scenes, copyrighted reference material without permission, generated caches, or unrelated Blender assets.
