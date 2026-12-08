#!/usr/bin/env python3
"""Validate the repository's installable Create 3D Model Skill."""

from __future__ import annotations

import re
import sys
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[1]
SKILL_DIR = ROOT / "skills" / "create-3d-model"
SKILL_FILE = SKILL_DIR / "SKILL.md"


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


def load_frontmatter(path: Path) -> tuple[dict[str, object], str]:
    text = path.read_text(encoding="utf-8")
    match = re.match(r"\A---\n(.*?)\n---\n", text, re.DOTALL)
    if not match:
        fail(f"{path.relative_to(ROOT)} has no valid YAML frontmatter")
    data = yaml.safe_load(match.group(1))
    if not isinstance(data, dict):
        fail(f"{path.relative_to(ROOT)} frontmatter must be a mapping")
    return data, text[match.end() :]


def validate_skill() -> None:
    required = [
        ROOT / "README.md",
        ROOT / "README.zh-CN.md",
        ROOT / "LICENSE",
        ROOT / "NOTICE",
        ROOT / "SECURITY.md",
        ROOT / "CONTRIBUTING.md",
        SKILL_FILE,
        SKILL_DIR / "LICENSE",
        SKILL_DIR / "UPSTREAM_LICENSE",
        SKILL_DIR / "agents" / "openai.yaml",
        SKILL_DIR / "references" / "capability-map.md",
        SKILL_DIR / "references" / "codex-integration.md",
    ]
    for path in required:
        if not path.is_file() or path.stat().st_size == 0:
            fail(f"required file is missing or empty: {path.relative_to(ROOT)}")

    frontmatter, body = load_frontmatter(SKILL_FILE)
    expected_keys = {"name", "description"}
    if set(frontmatter) != expected_keys:
        fail(f"SKILL.md frontmatter keys must be exactly {sorted(expected_keys)}")
    if frontmatter["name"] != SKILL_DIR.name:
        fail("skill name must match its directory name")
    description = frontmatter["description"]
    if not isinstance(description, str) or not description.strip():
        fail("skill description must be a non-empty string")
    if len(description) > 1024:
        fail("skill description exceeds 1024 characters")
    if len(SKILL_FILE.read_text(encoding="utf-8").splitlines()) > 500:
        fail("SKILL.md exceeds 500 lines")
    if "$create-3d-model" in body:
        fail("SKILL.md body should describe the workflow without self-invocation")

    forbidden_frontmatter = {
        "allowed-tools",
        "allowed_agents",
        "argument-hint",
        "disable-model-invocation",
        "model",
        "user-invocable",
    }
    if forbidden_frontmatter.intersection(frontmatter):
        fail("Claude-specific frontmatter remains in SKILL.md")

    interface_path = SKILL_DIR / "agents" / "openai.yaml"
    interface_data = yaml.safe_load(interface_path.read_text(encoding="utf-8"))
    interface = interface_data.get("interface") if isinstance(interface_data, dict) else None
    if not isinstance(interface, dict):
        fail("agents/openai.yaml must contain an interface mapping")
    for key in ("display_name", "short_description", "default_prompt"):
        if not isinstance(interface.get(key), str) or not interface[key].strip():
            fail(f"agents/openai.yaml is missing interface.{key}")
    if "$create-3d-model" not in interface["default_prompt"]:
        fail("default_prompt must explicitly invoke $create-3d-model")

    references = sorted((SKILL_DIR / "references").glob("*.md"))
    if not references:
        fail("the Skill has no reference files")
    skill_text = SKILL_FILE.read_text(encoding="utf-8")
    for reference in references:
        relative = f"references/{reference.name}"
        if relative not in skill_text:
            fail(f"SKILL.md does not link to {relative}")

    module_skills = sorted((SKILL_DIR / "references" / "modules").glob("*/SKILL.md"))
    if len(module_skills) != 29:
        fail(f"expected 29 routed modules, found {len(module_skills)}")
    module_names: set[str] = set()
    for module_skill in module_skills:
        module_frontmatter, _ = load_frontmatter(module_skill)
        module_name = module_frontmatter.get("name")
        if module_name != module_skill.parent.name:
            fail(f"module name does not match directory: {module_skill.relative_to(ROOT)}")
        module_names.add(module_skill.parent.name)
    required_modules = {
        "animation-quality-gate",
        "blender-export",
        "blender-modeling",
        "blender-pro-workflow",
        "blender-skill-harmonizer",
        "reference-analysis-validator",
        "reference-to-3d",
        "wireframe-to-3d",
    }
    missing_modules = sorted(required_modules - module_names)
    if missing_modules:
        fail(f"required routed modules are missing: {', '.join(missing_modules)}")

    helper_scripts = sorted((SKILL_DIR / "references" / "modules").glob("*/scripts/*.py"))
    if len(helper_scripts) != 26:
        fail(f"expected 26 helper scripts, found {len(helper_scripts)}")

    installed_text = "\n".join(
        path.read_text(encoding="utf-8")
        for path in SKILL_DIR.rglob("*")
        if path.is_file() and path.suffix in {".md", ".py", ".yaml"}
    )
    if "Pi Agent" in installed_text or "CLAUDE_SKILL_DIR" in installed_text:
        fail("Pi- or Claude-specific runtime guidance remains in the installable skill")
    if any(path.name == "__pycache__" for path in SKILL_DIR.rglob("*")):
        fail("generated Python cache directory remains in the installable skill")

    for asset in (
        ROOT / "examples" / "assets" / "lamp-blockout.png",
        ROOT / "examples" / "assets" / "lamp-final.png",
        ROOT / "examples" / "low-poly-desk-lamp-blockout.blend",
        ROOT / "examples" / "low-poly-desk-lamp-final.blend",
    ):
        if not asset.is_file() or asset.stat().st_size == 0:
            fail(f"example artifact is missing or empty: {asset.relative_to(ROOT)}")


def validate_markdown_links() -> None:
    link_pattern = re.compile(r"(?<!!)\[[^\]]+\]\(([^)]+)\)|!\[[^\]]*\]\(([^)]+)\)")
    for markdown in ROOT.rglob("*.md"):
        text = markdown.read_text(encoding="utf-8")
        for match in link_pattern.finditer(text):
            target = next(group for group in match.groups() if group is not None)
            target = target.strip().split("#", 1)[0]
            if not target or target.startswith(("/", "http://", "https://", "mailto:")):
                continue
            resolved = (markdown.parent / target).resolve()
            if not resolved.exists():
                fail(
                    f"broken relative link in {markdown.relative_to(ROOT)}: {target}"
                )


def main() -> None:
    validate_skill()
    validate_markdown_links()
    print("OK: Create 3D Model Skill metadata, 29 modules, 26 helpers, links, and examples are valid.")


if __name__ == "__main__":
    main()
