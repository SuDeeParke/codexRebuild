# Spec: Rebuild raw skills and package a Codex plugin

## Objective
Rebuild every skill under raw/skills into output/skills while preserving skill names, make each rebuilt skill self-contained for Codex usage, and package the result into a Codex plugin named engineering-lifecycle.

## Success Criteria
- Every raw skill exists in output/skills with the same directory name.
- Original skill contents are preserved.
- Related agents, commands, docs, hooks, and references are copied into the rebuilt skill directory when applicable.
- Each rebuilt SKILL.md includes a Codex companion section that points to those local resources.
- A manifest is emitted to summarize associations.
- A Codex plugin is emitted under output/plugin/engineering-lifecycle with a valid plugin manifest, plugin-level hooks, bundled skills, and hook self-test scripts.
