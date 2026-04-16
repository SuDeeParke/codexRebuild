$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$builder = Join-Path $PSScriptRoot "rebuild-skills.ps1"
$tempOutput = Join-Path $repoRoot "output-test"

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )

    if (-not $Condition) {
        throw $Message
    }
}

if (Test-Path $tempOutput) {
    Remove-Item -LiteralPath $tempOutput -Recurse -Force
}

& $builder -SourceRoot (Join-Path $repoRoot "raw") -OutputRoot $tempOutput

$rawSkillsDir = Join-Path $repoRoot "raw/skills"
$rebuiltSkillsDir = Join-Path $tempOutput "skills"

$rawSkillNames = Get-ChildItem -LiteralPath $rawSkillsDir -Directory | Select-Object -ExpandProperty Name | Sort-Object
$rebuiltSkillNames = Get-ChildItem -LiteralPath $rebuiltSkillsDir -Directory | Select-Object -ExpandProperty Name | Sort-Object

Assert-True ($rawSkillNames.Count -eq $rebuiltSkillNames.Count) "Skill count mismatch after rebuild."
Assert-True (@($rawSkillNames) -join "|" -eq (@($rebuiltSkillNames) -join "|")) "Skill names changed during rebuild."

$codeReviewSkill = Join-Path $rebuiltSkillsDir "code-review-and-quality"
Assert-True (Test-Path (Join-Path $codeReviewSkill "agents/code-reviewer.md")) "Missing code-reviewer agent for code-review-and-quality."
Assert-True (Test-Path (Join-Path $codeReviewSkill "commands/review.md")) "Missing review command for code-review-and-quality."
Assert-True (Test-Path (Join-Path $codeReviewSkill "references/security-checklist.md")) "Missing security reference for code-review-and-quality."

$testSkill = Join-Path $rebuiltSkillsDir "test-driven-development"
Assert-True (Test-Path (Join-Path $testSkill "agents/test-engineer.md")) "Missing test-engineer agent for test-driven-development."
Assert-True (Test-Path (Join-Path $testSkill "commands/test.md")) "Missing test command for test-driven-development."
Assert-True (Test-Path (Join-Path $testSkill "references/testing-patterns.md")) "Missing testing reference for test-driven-development."

$simplifySkill = Join-Path $rebuiltSkillsDir "code-simplification"
Assert-True (Test-Path (Join-Path $simplifySkill "commands/code-simplify.md")) "Missing code-simplify command for code-simplification."
Assert-True (Test-Path (Join-Path $simplifySkill "hooks/simplify-ignore.sh")) "Missing simplify-ignore hook for code-simplification."
Assert-True (Test-Path (Join-Path $simplifySkill "hooks/SIMPLIFY-IGNORE.md")) "Missing simplify-ignore docs for code-simplification."

$metaSkill = Join-Path $rebuiltSkillsDir "using-agent-skills"
Assert-True (Test-Path (Join-Path $metaSkill "hooks/session-start.sh")) "Missing session-start hook for using-agent-skills."
Assert-True (Test-Path (Join-Path $metaSkill "hooks/hooks.json")) "Missing hooks.json for using-agent-skills."

$skillFile = Join-Path $codeReviewSkill "SKILL.md"
$skillContent = Get-Content -LiteralPath $skillFile -Raw
Assert-True ($skillContent.Contains("## Codex Companion Files")) "Codex companion section was not added to SKILL.md."

Remove-Item -LiteralPath $tempOutput -Recurse -Force
Write-Host "rebuild-skills test passed"
