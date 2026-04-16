# Spec: Codex PostToolUse Hook

## Objective
Add a Codex-compatible `PostToolUse` hook to the generated local plugin without installing the plugin or modifying any user environment.

## Scope
- Update only files under `output/engineering-workflow`.
- Register a `PostToolUse` hook for `Write|Edit`.
- Add a script that emits a concise verification reminder after file writes/edits.
- Keep the hook conservative: do not mutate files and do not depend on undocumented payload fields.

## Success Criteria
- `hooks.json` remains valid JSON.
- `hooks.json` includes `hooks.PostToolUse`.
- The `PostToolUse` entry matches `Write|Edit`.
- The referenced hook script exists.
- The hook script runs locally and prints a verification reminder.
