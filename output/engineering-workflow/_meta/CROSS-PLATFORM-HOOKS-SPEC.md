# Spec: Cross-Platform Plugin Hooks

## Objective
Make the generated Codex plugin hooks portable across macOS, Linux, and Windows without changing any skill name or skill content.

## Constraints
- Do not modify files under `output/engineering-workflow/skills/**`.
- Keep the plugin generated-only; no installation steps and no environment changes.
- Keep hook behavior conservative and non-mutating.

## Success Criteria
- `hooks.json` uses a command path that is portable across macOS, Linux, and Windows.
- Plugin-level hook scripts no longer depend on `pwsh` or `bash`.
- Session start hook still injects the `using-agent-skills` meta-skill.
- Post tool use hook still emits a verification reminder after `Write|Edit`.
- Plugin self-tests pass locally.
