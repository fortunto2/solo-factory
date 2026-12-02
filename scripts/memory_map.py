#!/usr/bin/env python3
# solo-verify: allow long-module — one stdlib file run directly, documented in
# CLAUDE.md as `python scripts/memory_map.py`; splitting it would trade the single
# thing it offers a stranger for tidiness nobody reading it asked for. It sits a
# few lines over 1000, and shaving those to pass a threshold would be the same
# formality as waiving it without a reason.
"""
Claude Code Memory Map — replicates Claude Code's memory loading algorithm.

Shows exactly which CLAUDE.md files, rules, auto-memory, and imports
are loaded for a given working directory.

Usage:
    python scripts/memory_map.py                    # from CWD
    python scripts/memory_map.py /path/to/project   # for specific dir
    python scripts/memory_map.py --all-projects     # scan all active projects
    python scripts/memory_map.py --json             # JSON output
    python scripts/memory_map.py --audit            # show optimization hints
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field
from functools import cached_property
from pathlib import Path

# ── Rich (optional, fallback to plain text) ───────────────────────

try:
    from rich.console import Console
    from rich.panel import Panel
    from rich.table import Table
    from rich.text import Text
    from rich.tree import Tree

    HAS_RICH = True
except ImportError:
    HAS_RICH = False

# ── Constants ──────────────────────────────────────────────────────

MANAGED_POLICY = Path("/Library/Application Support/ClaudeCode/CLAUDE.md")
USER_CLAUDE = Path.home() / ".claude" / "CLAUDE.md"
USER_RULES = Path.home() / ".claude" / "rules"
AUTO_MEMORY_BASE = Path.home() / ".claude" / "projects"
AUTO_MEMORY_LIMIT = 200  # lines loaded at startup


# ── Data ───────────────────────────────────────────────────────────


@dataclass
class MemoryFile:
    path: Path
    kind: str  # managed | user | user_rule | auto_memory | project | project_rule | local | child | import | skill
    priority: int
    lines: int = 0
    loaded_lines: int = 0  # for auto-memory (capped at 200)
    conditional: bool = False  # path-scoped rules
    paths_filter: list[str] = field(default_factory=list)
    imported_by: str | None = None
    exists: bool = True

    @property
    def size_display(self) -> str:
        if self.loaded_lines and self.loaded_lines != self.lines:
            return f"{self.loaded_lines}/{self.lines} lines"
        return f"{self.lines} lines"

    @cached_property
    def chars(self) -> int:
        """Approximate char count. Read once: every view asks for it several times."""
        try:
            return len(self.path.read_text())
        except Exception:
            return 0

    def to_dict(self) -> dict:
        d = {
            "path": str(self.path),
            "kind": self.kind,
            "priority": self.priority,
            "lines": self.lines,
            "exists": self.exists,
        }
        if self.loaded_lines and self.loaded_lines != self.lines:
            d["loaded_lines"] = self.loaded_lines
        if self.conditional:
            d["conditional"] = True
            d["paths_filter"] = self.paths_filter
        if self.imported_by:
            d["imported_by"] = self.imported_by
        return d


# ── Helpers ────────────────────────────────────────────────────────


def count_lines(path: Path) -> int:
    try:
        return len(path.read_text().splitlines())
    except Exception:
        return 0


def find_git_root(path: Path) -> Path | None:
    try:
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            cwd=path,
            capture_output=True,
            text=True,
            timeout=5,
            # git reads these before `cwd`, so a caller that exports them would
            # have this report another repository's root as the one we are in.
            env={
                k: v
                for k, v in os.environ.items()
                if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")
            },
        )
        if result.returncode == 0:
            return Path(result.stdout.strip())
    except Exception:
        pass
    return None


def get_project_key(cwd: Path) -> str:
    """Derive auto-memory project key from CWD (matches Claude Code format)."""
    git_root = find_git_root(cwd)
    base = git_root if git_root else cwd
    # Claude Code format: absolute path with / replaced by -
    return str(base).replace("/", "-")


def parse_rule_frontmatter(path: Path) -> list[str]:
    """Extract paths: field from YAML frontmatter in .claude/rules/*.md."""
    try:
        text = path.read_text()
    except Exception:
        return []
    if not text.startswith("---"):
        return []
    end = text.find("---", 3)
    if end == -1:
        return []
    frontmatter = text[3:end]
    paths = []
    in_paths = False
    for line in frontmatter.splitlines():
        stripped = line.strip()
        if stripped.startswith("paths:"):
            in_paths = True
            continue
        if in_paths:
            if stripped.startswith("- "):
                val = stripped[2:].strip().strip("\"'")
                paths.append(val)
            elif stripped and not stripped.startswith("#"):
                break
    return paths


def find_imports(
    path: Path, depth: int = 0, seen: set | None = None
) -> list[MemoryFile]:
    """Find @-imports in a memory file (max depth 5)."""
    if depth >= 5:
        return []
    if seen is None:
        seen = set()
    canonical = path.resolve()
    if canonical in seen:
        return []
    seen.add(canonical)

    try:
        text = path.read_text()
    except Exception:
        return []

    imports = []
    # Match @path references NOT inside code blocks or code spans
    in_code_block = False
    for line in text.splitlines():
        if line.strip().startswith("```"):
            in_code_block = not in_code_block
            continue
        if in_code_block:
            continue
        # Skip code spans
        line_no_spans = re.sub(r"`[^`]+`", "", line)
        # Match @path — any path-like string; file existence check filters false positives
        for match in re.finditer(r"@(~?[\w./_-]+)", line_no_spans):
            ref = match.group(1)
            # Resolve path
            if ref.startswith("~"):
                target = Path(ref).expanduser()
            else:
                target = path.parent / ref
            target = target.resolve()
            if target.exists() and target not in seen:
                mf = MemoryFile(
                    path=target,
                    kind="import",
                    priority=50,
                    lines=count_lines(target),
                    loaded_lines=count_lines(target),
                    imported_by=str(path),
                )
                imports.append(mf)
                imports.extend(find_imports(target, depth + 1, seen))
    return imports


def short_path(p: Path) -> str:
    """Shorten path for display."""
    return str(p).replace(str(Path.home()), "~")


# ── Main loader ────────────────────────────────────────────────────


def _auto_memory_files(cwd: Path) -> list[MemoryFile]:
    """MEMORY.md (first AUTO_MEMORY_LIMIT lines load) and its on-demand topic files."""
    auto_memory = AUTO_MEMORY_BASE / get_project_key(cwd) / "memory" / "MEMORY.md"
    if not auto_memory.exists():
        return []
    total = count_lines(auto_memory)
    found = [
        MemoryFile(
            path=auto_memory.resolve(),
            kind="auto_memory",
            priority=0,
            lines=total,
            loaded_lines=min(total, AUTO_MEMORY_LIMIT),
        )
    ]
    for topic in sorted(auto_memory.parent.glob("*.md")):
        if topic.name != "MEMORY.md":
            found.append(_on_demand(topic, "auto_memory_topic"))
    return found


def _on_demand(path: Path, kind: str) -> MemoryFile:
    return MemoryFile(
        path=path.resolve(),
        kind=kind,
        priority=0,
        lines=count_lines(path),
        loaded_lines=0,
    )


def _child_files(cwd: Path) -> list[MemoryFile]:
    """CLAUDE.md in subdirectories: read when Claude works there, not at startup."""
    return [
        _on_demand(child_claude, "child")
        for child_claude in sorted(cwd.rglob("*/CLAUDE.md"))
        if child_claude.parent != cwd  # skip CWD's own CLAUDE.md
    ]


def _skill_files(cwd: Path) -> list[MemoryFile]:
    """.md files under .claude/skills and .agents/skills, loaded when invoked.

    Files inside references/, scripts/ and assets/ are not skills.
    """
    skip_subdirs = {"references", "scripts", "assets"}
    found = []
    for skills_dir in [cwd / ".claude" / "skills", cwd / ".agents" / "skills"]:
        if skills_dir.exists():
            for skill_file in sorted(skills_dir.rglob("*.md")):
                rel = skill_file.relative_to(skills_dir)
                if any(part in skip_subdirs for part in rel.parts[:-1]):
                    continue
                found.append(_on_demand(skill_file, "skill"))
    return found


def load_memory_map(cwd: Path) -> list[MemoryFile]:
    """Replicate Claude Code's memory loading algorithm."""
    memories: list[MemoryFile] = []
    priority = 0

    def add(path: Path, kind: str, **kwargs) -> MemoryFile | None:
        nonlocal priority
        priority += 1
        resolved = path.resolve() if path.exists() else path
        if not resolved.exists():
            return None
        lines = count_lines(resolved)
        mf = MemoryFile(
            path=resolved,
            kind=kind,
            priority=priority,
            lines=lines,
            loaded_lines=kwargs.get("loaded_lines", lines),
            conditional=kwargs.get("conditional", False),
            paths_filter=kwargs.get("paths_filter", []),
        )
        memories.append(mf)
        # Check for imports
        memories.extend(find_imports(resolved))
        return mf

    # 1. Managed policy
    if MANAGED_POLICY.exists():
        add(MANAGED_POLICY, "managed")

    # 2. User memory
    add(USER_CLAUDE, "user")

    # 3. User rules
    if USER_RULES.exists():
        for rule in sorted(USER_RULES.rglob("*.md")):
            paths_filter = parse_rule_frontmatter(rule)
            add(
                rule,
                "user_rule",
                conditional=bool(paths_filter),
                paths_filter=paths_filter,
            )

    # 4. Auto-memory
    for mf in _auto_memory_files(cwd):
        priority += 1
        mf.priority = priority
        memories.append(mf)

    # 5. Directory hierarchy (root → CWD)
    hierarchy = []
    current = cwd.resolve()
    while current != current.parent:  # stop before /
        hierarchy.append(current)
        current = current.parent

    # Walk from top (closest to /) down to CWD
    for level in reversed(hierarchy):
        # CLAUDE.md
        add(level / "CLAUDE.md", "project")
        # CLAUDE.local.md (at every level, not just CWD)
        add(level / "CLAUDE.local.md", "local")
        # .claude/CLAUDE.md
        add(level / ".claude" / "CLAUDE.md", "project")
        # .claude/rules/*.md
        rules_dir = level / ".claude" / "rules"
        if rules_dir.exists():
            for rule in sorted(rules_dir.rglob("*.md")):
                paths_filter = parse_rule_frontmatter(rule)
                add(
                    rule,
                    "project_rule",
                    conditional=bool(paths_filter),
                    paths_filter=paths_filter,
                )

    # Deduplicate by resolved path (keep first occurrence = higher priority)
    seen_paths: set[Path] = set()
    deduped: list[MemoryFile] = []
    for m in memories:
        canonical = m.path.resolve()
        if canonical in seen_paths:
            continue
        seen_paths.add(canonical)
        deduped.append(m)
    memories = deduped

    # 7. Child directories, 8. skills: detected, not loaded at startup
    for mf in _child_files(cwd) + _skill_files(cwd):
        priority += 1
        mf.priority = priority
        memories.append(mf)

    return memories


# ── Audit ─────────────────────────────────────────────────────────


# What the documentation calls the startup context budget, in characters.
CONTEXT_BUDGET = 40000


@dataclass
class Partition:
    """The memory list split the way every view of it needs."""

    startup: list[MemoryFile]
    always: list[MemoryFile]
    conditional: list[MemoryFile]
    on_demand: list[MemoryFile]
    skills: list[MemoryFile]
    base_chars: int  # always loaded
    max_chars: int  # every conditional rule active

    @property
    def base_pct(self) -> int:
        return int(self.base_chars / CONTEXT_BUDGET * 100)

    @property
    def max_pct(self) -> int:
        return int(self.max_chars / CONTEXT_BUDGET * 100)


def partition(memories: list[MemoryFile]) -> Partition:
    startup = [
        m for m in memories if m.kind not in ("child", "auto_memory_topic", "skill")
    ]
    always = [m for m in startup if not m.conditional]
    return Partition(
        startup=startup,
        always=always,
        conditional=[m for m in startup if m.conditional],
        on_demand=[m for m in memories if m.kind in ("child", "auto_memory_topic")],
        skills=[m for m in memories if m.kind == "skill"],
        base_chars=sum(m.chars for m in always),
        max_chars=sum(m.chars for m in startup),
    )


def split_skills(
    skills: list[MemoryFile],
) -> tuple[list[MemoryFile], list[MemoryFile], list[MemoryFile]]:
    """(proper, legacy, refs): SKILL.md files, .md files in a folder that has no
    SKILL.md, and .md files sitting next to one."""
    with_skill_md = {s.path.parent for s in skills if s.path.name == "SKILL.md"}
    proper = [s for s in skills if s.path.name == "SKILL.md"]
    others = [s for s in skills if s.path.name != "SKILL.md"]
    legacy = [s for s in others if s.path.parent not in with_skill_md]
    refs = [s for s in others if s.path.parent in with_skill_md]
    return proper, legacy, refs


def paths_summary(m: MemoryFile) -> str:
    """First two `paths:` globs of a conditional rule, then a count of the rest."""
    text = ", ".join(m.paths_filter[:2])
    if len(m.paths_filter) > 2:
        text += f" +{len(m.paths_filter) - 2}"
    return text


def section_headers(text: str) -> list[str]:
    """Lower-cased `## ` headings, in order."""
    return [
        line.strip().lstrip("#").strip().lower()
        for line in text.splitlines()
        if line.startswith("## ")
    ]


def _audit_broken_symlinks(memories: list[MemoryFile]) -> list[str]:
    hints = []
    for m in memories:
        if m.path.is_symlink():
            target = m.path.resolve()
            if not target.exists():
                hints.append(
                    f"BROKEN SYMLINK: {short_path(m.path)} → {short_path(target)} (target missing)"
                )
    return hints


def _audit_budget(part: Partition) -> list[str]:
    """Base = always loaded, max = all rules active."""
    budget = CONTEXT_BUDGET
    base_chars, max_chars = part.base_chars, part.max_chars
    base_pct, max_pct = part.base_pct, part.max_pct
    if part.conditional:
        hints = [
            f"BUDGET: base {base_chars:,}c ({base_pct}%) / max {max_chars:,}c ({max_pct}%) of {budget // 1000}k"
        ]
    else:
        hints = [f"BUDGET: {base_chars:,}c ({base_pct}%) of {budget // 1000}k"]

    if base_chars > budget:
        hints.append(
            f"OVER BUDGET: base context {base_chars - budget:,} chars over limit."
        )
    elif max_chars > budget:
        hints.append(
            f"MAX OVER BUDGET: worst-case {max_chars - budget:,} chars over limit (when all rules active)."
        )
    return hints


def _audit_file_shape(startup: list[MemoryFile]) -> list[str]:
    """Large files, then rules that load unconditionally."""
    hints = []
    for m in startup:
        mc = m.chars
        if m.lines > 300 or mc > 10000:
            pct_file = int(mc / CONTEXT_BUDGET * 100)
            hints.append(
                f"LARGE: {short_path(m.path)} ({m.lines}L / {mc:,}c = {pct_file}% of budget) — consider splitting"
            )
    for m in startup:
        if m.kind == "project_rule" and not m.conditional and m.lines > 30:
            hints.append(
                f"UNCONDITIONAL: {short_path(m.path)} ({m.lines} lines) — add paths: frontmatter to make conditional"
            )
    return hints


def _audit_dead_rules(startup: list[MemoryFile], cwd: Path) -> list[str]:
    """Conditional rules whose `paths:` globs match nothing."""
    hints = []
    for m in startup:
        if m.conditional and m.paths_filter:
            if not any(next(cwd.glob(p), None) for p in m.paths_filter):
                hints.append(
                    f"DEAD RULE: {short_path(m.path)} — paths: {m.paths_filter} match no files in {short_path(cwd)}"
                )
    return hints


def _audit_chain_gaps(startup: list[MemoryFile], cwd: Path) -> list[str]:
    """Parents between CWD and the git root that hold projects but no CLAUDE.md."""
    if not any(m.kind == "project" for m in startup):
        return []
    hints = []
    deepest = cwd.resolve()
    chain_root = find_git_root(cwd) or deepest
    current = deepest.parent
    while current != current.parent and current != chain_root.parent:
        expected = current / "CLAUDE.md"
        if (
            current.name
            and not current.name.startswith(".")
            and any(
                d.is_dir() and (d / "CLAUDE.md").exists() for d in current.iterdir()
            )
            and not expected.exists()
        ):
            hints.append(
                f"CHAIN GAP: {short_path(current)} has child projects but no CLAUDE.md"
            )
        current = current.parent
    return hints


def _audit_essential_sections(cwd: Path) -> list[str]:
    """CWD's CLAUDE.md should say how the project is laid out and how to run it."""
    cwd_claude = cwd / "CLAUDE.md"
    if not cwd_claude.exists():
        return []
    try:
        headers = set(section_headers(cwd_claude.read_text()))
    except Exception:
        return []
    missing = []
    if not any("structure" in h or "directory" in h or "layout" in h for h in headers):
        missing.append("project structure")
    if not any("command" in h or "usage" in h or "make" in h for h in headers):
        missing.append("commands/usage")
    if not missing:
        return []
    return [
        f"INCOMPLETE: {short_path(cwd_claude)} missing sections: {', '.join(missing)}"
    ]


def _audit_duplicate_sections(startup: list[MemoryFile]) -> list[str]:
    """The same `## ` heading in more than one startup file."""
    files_by_header: dict[str, list[str]] = {}
    seen: set[str] = set()
    for m in startup:
        try:
            text = m.path.read_text()
        except Exception:
            continue
        fpath = short_path(m.path)
        if fpath in seen:
            continue
        seen.add(fpath)
        for h in section_headers(text):
            files_by_header.setdefault(h, []).append(fpath)
    return [
        f"DUPLICATE: section '{header}' appears in {', '.join(files)}"
        for header, files in files_by_header.items()
        if len(files) > 1
    ]


def _audit_local_ignored(cwd: Path) -> list[str]:
    local_md = cwd / "CLAUDE.local.md"
    if not local_md.exists():
        return []
    gitignore = cwd / ".gitignore"
    if gitignore.exists():
        try:
            if "CLAUDE.local.md" in gitignore.read_text():
                return []
        except Exception:
            pass
    return [f"LOCAL NOT IGNORED: {short_path(local_md)} exists but not in .gitignore"]


GENERIC_RULE_NAMES = {"rules.md", "misc.md", "other.md", "notes.md", "extra.md"}


def _audit_memory_practices(memories: list[MemoryFile]) -> list[str]:
    """Per code.claude.com/docs/en/memory: MEMORY.md length, rule file names."""
    hints = []
    for m in memories:
        if m.kind == "auto_memory" and m.lines > AUTO_MEMORY_LIMIT:
            hints.append(
                f"AUTO-MEMORY LONG: {short_path(m.path)} ({m.lines}L) — only first 200 loaded. Move details to topic files"
            )
    for m in memories:
        if m.kind in ("project_rule", "user_rule"):
            if m.path.name.lower() in GENERIC_RULE_NAMES:
                hints.append(
                    f"GENERIC RULE NAME: {short_path(m.path)} — use descriptive name (e.g., testing.md, api-design.md)"
                )
    return hints


def _audit_skill_frontmatter(s: MemoryFile) -> list[str]:
    try:
        text = s.path.read_text()
    except Exception:
        return []
    if not text.startswith("---"):
        return [
            f"SKILL NO FRONTMATTER: {short_path(s.path)} — add name: and description:"
        ]
    end = text.find("---", 3)
    if end == -1:
        return []
    fields = [line.strip() for line in text[3:end].splitlines()]
    hints = []
    if not any(f.startswith("name:") for f in fields):
        hints.append(f"SKILL NO NAME: {short_path(s.path)} — add name: field")
    if not any(f.startswith("description:") for f in fields):
        hints.append(
            f"SKILL NO DESC: {short_path(s.path)} — add description: with trigger phrases"
        )
    if s.lines > 200:
        hints.append(
            f"SKILL LARGE: {short_path(s.path)} ({s.lines}L) — move details to references/"
        )
    return hints


def _audit_skills(skills: list[MemoryFile]) -> list[str]:
    if not skills:
        return []
    proper, legacy, _refs = split_skills(skills)
    # Grouped by folder, folders in order of first appearance.
    order = {p: i for i, p in enumerate(dict.fromkeys(s.path.parent for s in skills))}
    hints = [
        f"LEGACY SKILL: {short_path(f.path)} — migrate to {f.path.parent.name}/SKILL.md"
        for f in sorted(legacy, key=lambda f: order[f.path.parent])
    ]
    for s in proper:
        hints.extend(_audit_skill_frontmatter(s))
    if len(proper) > 20:
        hints.append(
            f"SKILL OVERLOAD: {len(proper)} skills — consider selective enablement or skill packs"
        )
    return hints


def audit_memory(
    memories: list[MemoryFile], cwd: Path | None = None, part: Partition | None = None
) -> list[str]:
    """Analyze memory map and return optimization hints."""
    part = part or partition(memories)
    startup = part.startup

    hints = _audit_broken_symlinks(memories)
    hints += _audit_budget(part)
    hints += _audit_file_shape(startup)
    if cwd:
        hints += _audit_dead_rules(startup, cwd)
        hints += _audit_chain_gaps(startup, cwd)
        hints += _audit_essential_sections(cwd)
    hints += _audit_duplicate_sections(startup)
    if cwd:
        hints += _audit_local_ignored(cwd)
    hints += _audit_memory_practices(memories)
    hints += _audit_skills(part.skills)

    if not any(m.kind == "auto_memory" for m in memories):
        hints.append("NO AUTO-MEMORY: consider enabling for cross-session learning")

    if not hints:
        hints.append("All good — no issues found.")

    return hints


# ── Display ────────────────────────────────────────────────────────

KIND_LABELS = {
    "managed": "Managed Policy",
    "user": "User Memory",
    "user_rule": "User Rule",
    "auto_memory": "Auto Memory",
    "auto_memory_topic": "Auto Topic (on-demand)",
    "project": "Project",
    "project_rule": "Project Rule",
    "local": "Local",
    "child": "Child (on-demand)",
    "import": "Import (@)",
    "skill": "Skill",
}

KIND_COLORS = {
    "managed": "red",
    "user": "cyan",
    "user_rule": "cyan",
    "auto_memory": "magenta",
    "auto_memory_topic": "dim magenta",
    "project": "green",
    "project_rule": "yellow",
    "local": "blue",
    "child": "dim",
    "import": "dim cyan",
    "skill": "bright_blue",
}

KIND_MARKERS = {
    "managed": "!!",
    "user": "~~",
    "user_rule": "~r",
    "auto_memory": "am",
    "auto_memory_topic": "at",
    "project": ">>",
    "project_rule": "pr",
    "local": "**",
    "child": "..",
    "import": "@@",
    "skill": "sk",
}


def display_rich(
    cwd: Path, memories: list[MemoryFile], show_audit: bool = False
) -> None:
    """Rich tree display."""
    console = Console()
    git_root = find_git_root(cwd)

    part = partition(memories)
    always, conditional = part.always, part.conditional
    on_demand, skills = part.on_demand, part.skills
    base_chars, max_chars = part.base_chars, part.max_chars

    # Header
    header = Text()
    header.append(f"CWD: {cwd}\n", style="bold")
    if git_root:
        header.append(f"Git: {git_root}\n", style="dim")
    header.append(f"Key: {get_project_key(cwd)}", style="dim")

    tree = Tree(
        Panel(header, title="Claude Code Memory Map", border_style="blue"),
        guide_style="dim",
    )

    # Budget line
    budget = CONTEXT_BUDGET
    base_pct, max_pct = part.base_pct, part.max_pct
    budget_style = "green" if base_pct < 50 else ("yellow" if base_pct < 75 else "red")
    tree.add(
        f"[{budget_style}]Budget: {base_chars:,}c base ({base_pct}%)"
        + (f" / {max_chars:,}c max ({max_pct}%)" if conditional else "")
        + f" of {budget // 1000}k[/]"
    )

    # Always-loaded branch
    always_branch = tree.add(
        f"[bold green]Always loaded[/] ({len(always)} files, {base_chars:,}c)"
    )
    for m in always:
        color = KIND_COLORS.get(m.kind, "white")
        label = KIND_LABELS.get(m.kind, m.kind)
        name = m.path.name
        size = (
            f"{m.loaded_lines}L / {m.chars:,}c" if m.chars > 0 else f"{m.loaded_lines}L"
        )
        entry = f"[{color}]{name}[/] [dim]{label} | {size}[/]"
        if m.imported_by:
            entry += f" [dim italic](from {Path(m.imported_by).name})[/]"
        always_branch.add(entry)

    # Conditional rules branch
    if conditional:
        cond_chars = sum(m.chars for m in conditional)
        cond_branch = tree.add(
            f"[bold yellow]Conditional rules[/] ({len(conditional)} files, {cond_chars:,}c — loaded by paths:)"
        )
        for m in conditional:
            name = m.path.name
            size = (
                f"{m.loaded_lines}L / {m.chars:,}c"
                if m.chars > 0
                else f"{m.loaded_lines}L"
            )
            paths_str = paths_summary(m)
            entry = f"[yellow]{name}[/] [dim]{size} → {paths_str}[/]"
            cond_branch.add(entry)

    # On-demand branch
    if on_demand:
        od_branch = tree.add(f"[dim]On-demand[/] ({len(on_demand)} files)")
        for m in on_demand:
            od_branch.add(f"[dim]{short_path(m.path)} ({m.lines} lines)[/]")

    # Skills branch
    if skills:
        proper, true_legacy, refs = split_skills(skills)

        skills_label = f"[bold bright_blue]Skills[/] ({len(proper)}"
        if true_legacy:
            skills_label += f", {len(true_legacy)} legacy"
        skills_label += ")"
        sk_branch = tree.add(skills_label)
        for s in proper:
            folder = s.path.parent.name
            ref_count = sum(1 for r in refs if r.path.parent == s.path.parent)
            ref_note = f" +{ref_count} refs" if ref_count else ""
            sk_branch.add(f"[bright_blue]{folder}/[/] [dim]{s.lines}L{ref_note}[/]")
        for s in true_legacy:
            sk_branch.add(f"[dim yellow]{s.path.name}[/] [dim]{s.lines}L (legacy)[/]")

    console.print(tree)

    # Audit
    if show_audit:
        hints = audit_memory(memories, cwd, part)
        if hints:
            console.print()
            table = Table(title="Audit Hints", border_style="yellow", show_lines=True)
            table.add_column("Type", style="bold", width=15)
            table.add_column("Details")
            for h in hints:
                parts = h.split(": ", 1)
                if len(parts) == 2:
                    table.add_row(parts[0], parts[1])
                else:
                    table.add_row("INFO", h)
            console.print(table)


def _print_plain_entries(files: list[MemoryFile]) -> None:
    for m in files:
        marker = KIND_MARKERS.get(m.kind, "  ")
        label = KIND_LABELS.get(m.kind, m.kind)
        display_path = short_path(m.path)
        size = m.size_display
        imp = (
            f" (from {m.imported_by.replace(str(Path.home()), '~')})"
            if m.imported_by
            else ""
        )
        print(f"  [{marker}] {display_path}")
        print(f"       {label} | {size}{imp}")


def display_plain(
    cwd: Path, memories: list[MemoryFile], show_audit: bool = False
) -> None:
    """Plain text fallback display."""
    part = partition(memories)
    always, conditional = part.always, part.conditional
    on_demand_list, skills_list = part.on_demand, part.skills
    base_chars, max_chars = part.base_chars, part.max_chars

    print(f"\n{'=' * 60}")
    print("  Claude Code Memory Map")
    print(f"  CWD: {cwd}")
    git_root = find_git_root(cwd)
    if git_root:
        print(f"  Git: {git_root}")
    print(f"  Project key: {get_project_key(cwd)}")
    budget = CONTEXT_BUDGET
    base_pct, max_pct = part.base_pct, part.max_pct
    budget_line = f"  Budget: {base_chars:,}c base ({base_pct}%)"
    if conditional:
        budget_line += f" / {max_chars:,}c max ({max_pct}%)"
    budget_line += f" of {budget // 1000}k"
    print(budget_line)
    print(f"{'=' * 60}\n")

    # Always loaded
    print(f"  Always loaded ({len(always)} files, {base_chars:,}c):")
    print(f"  {'─' * 50}")
    _print_plain_entries(always)
    print()

    # Conditional rules
    if conditional:
        cond_chars = sum(m.chars for m in conditional)
        print(f"  Conditional rules ({len(conditional)} files, {cond_chars:,}c):")
        print(f"  {'─' * 50}")
        for m in conditional:
            marker = KIND_MARKERS.get(m.kind, "  ")
            display_path = short_path(m.path)
            size = m.size_display
            paths_str = paths_summary(m)
            print(f"  [{marker}] {display_path}")
            print(f"       {size} → {paths_str}")
        print()

    # On-demand
    if on_demand_list:
        print(f"  On-demand ({len(on_demand_list)} files):")
        print(f"  {'─' * 50}")
        _print_plain_entries(on_demand_list)
        print()

    # Skills
    if skills_list:
        proper, true_legacy, refs = split_skills(skills_list)
        label = f"  Skills ({len(proper)}"
        if true_legacy:
            label += f", {len(true_legacy)} legacy"
        label += "):"
        print(label)
        print(f"  {'─' * 50}")
        for s in proper:
            folder = s.path.parent.name
            ref_count = sum(1 for r in refs if r.path.parent == s.path.parent)
            ref_note = f" +{ref_count} refs" if ref_count else ""
            print(f"  [sk] {folder}/ ({s.lines}L{ref_note})")
        for s in true_legacy:
            print(f"  [sk] {s.path.name} ({s.lines}L) — legacy")
        print()

    if show_audit:
        hints = audit_memory(memories, cwd, part)
        print(f"  {'─' * 50}")
        print("  Audit:")
        for h in hints:
            print(f"    {h}")
        print()


def display_json(memories: list[MemoryFile]) -> None:
    print(json.dumps([m.to_dict() for m in memories], indent=2, default=str))


# ── CLI ────────────────────────────────────────────────────────────


def main():
    args = sys.argv[1:]

    output_json = "--json" in args
    args = [a for a in args if a != "--json"]

    show_audit = "--audit" in args
    args = [a for a in args if a != "--audit"]

    all_projects = "--all-projects" in args
    args = [a for a in args if a != "--all-projects"]

    plain = "--plain" in args
    args = [a for a in args if a != "--plain"]

    use_rich = HAS_RICH and not plain and not output_json

    if all_projects:
        # Scan CWD (or parent) for subdirectories with CLAUDE.md
        scan_root = Path.cwd()
        dirs = sorted(
            [
                d
                for d in scan_root.iterdir()
                if d.is_dir() and (d / "CLAUDE.md").exists()
            ]
        )

        all_maps = {}
        for d in dirs:
            memories = load_memory_map(d)
            if output_json:
                all_maps[str(d)] = [m.to_dict() for m in memories]
            elif use_rich:
                display_rich(d, memories, show_audit)
            else:
                display_plain(d, memories, show_audit)

        if output_json:
            print(json.dumps(all_maps, indent=2, default=str))
        return

    cwd = Path(args[0]).resolve() if args else Path.cwd()
    if not cwd.exists():
        print(f"Error: {cwd} does not exist", file=sys.stderr)
        sys.exit(1)

    memories = load_memory_map(cwd)

    if output_json:
        display_json(memories)
    elif use_rich:
        display_rich(cwd, memories, show_audit)
    else:
        display_plain(cwd, memories, show_audit)


if __name__ == "__main__":
    main()
