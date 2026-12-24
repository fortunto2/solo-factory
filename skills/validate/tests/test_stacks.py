"""Every stack /validate can pick exists as a template, so /scaffold does not have to improvise."""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def test_every_offered_stack_has_a_template():
    skill = (ROOT / "skills" / "validate" / "SKILL.md").read_text()
    rules = skill.partition("**Auto-detection rules**")[2].partition("\n\n   If auto-")[
        0
    ]
    offered = {
        name
        for line in rules.splitlines()
        if "→" in line
        for name in re.findall(r"`([\w-]+)`", line.split("→")[1])
    }
    templates = {p.stem for p in (ROOT / "templates" / "stacks").glob("*.yaml")}
    assert "nextjs-supabase" in offered
    assert offered <= templates, offered - templates
