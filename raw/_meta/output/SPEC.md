# Spec: Rebuild raw skills for Codex

## Objective
Rebuild every skill under raw/skills into output/skills while preserving skill names and making each rebuilt skill self-contained for Codex usage.

## Success Criteria
- Every raw skill exists in output/skills with the same directory name.
- Original skill contents are preserved.
- Related agents, commands, docs, hooks, and references are copied into the rebuilt skill directory when applicable.
- Each rebuilt SKILL.md includes a Codex companion section that points to those local resources.
- A manifest is emitted to summarize associations.
