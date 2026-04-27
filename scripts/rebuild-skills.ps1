param(
    [string]$SourceRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) "raw"),
    [string]$OutputRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) "output"),
    [string]$PluginName = "engineering-lifecycle"
)

$ErrorActionPreference = "Stop"

function Get-FileText {
    param([string]$Path)
    return Get-Content -LiteralPath $Path -Raw
}

function Ensure-Directory {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path | Out-Null
    }
}

function Get-PluginDisplayName {
    param([string]$PluginName)

    return (($PluginName -split '-') | Where-Object { $_ } | ForEach-Object {
        if ($_.Length -eq 1) {
            $_.ToUpperInvariant()
        }
        else {
            $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1)
        }
    }) -join ' '
}

function Write-JsonFile {
    param(
        [string]$Path,
        [object]$Payload
    )

    $dir = Split-Path -Parent $Path
    if ($dir) {
        Ensure-Directory $dir
    }

    $json = $Payload | ConvertTo-Json -Depth 10
    Set-Content -LiteralPath $Path -Value $json
}

function Copy-FilesIntoBucket {
    param(
        [string[]]$Files,
        [string]$BucketName,
        [string]$SkillOutputDir,
        [string]$SourceRoot
    )

    if (-not $Files -or $Files.Count -eq 0) {
        return
    }

    $bucketDir = Join-Path $SkillOutputDir $BucketName
    Ensure-Directory $bucketDir

    foreach ($file in ($Files | Sort-Object -Unique)) {
        $relative = $file.Substring($SourceRoot.Length).TrimStart('\', '/')
        $segments = $relative -split '[\\/]'
        if ($segments.Count -lt 2) {
            continue
        }

        $target = Join-Path $bucketDir $segments[-1]
        Copy-Item -LiteralPath $file -Destination $target -Force
    }
}

function Add-RelativeMatches {
    param(
        [hashtable]$Map,
        [string]$Bucket,
        [string[]]$Matches
    )

    if (-not $Map.ContainsKey($Bucket)) {
        $Map[$Bucket] = New-Object System.Collections.Generic.List[string]
    }

    foreach ($match in $Matches) {
        if (-not [string]::IsNullOrWhiteSpace($match)) {
            $Map[$Bucket].Add($match)
        }
    }
}

function Get-AssociationLeafNames {
    param(
        [hashtable]$Map,
        [string]$Bucket
    )

    if (-not $Map.ContainsKey($Bucket) -or $Map[$Bucket].Count -eq 0) {
        return @()
    }

    return @($Map[$Bucket] | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { Split-Path $_ -Leaf } | Sort-Object -Unique)
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$skillsSource = Join-Path $SourceRoot "skills"
$pluginDisplayName = Get-PluginDisplayName -PluginName $PluginName

if (Test-Path -LiteralPath $OutputRoot) {
    Remove-Item -LiteralPath $OutputRoot -Recurse -Force
}

Ensure-Directory $OutputRoot
$skillsOutput = Join-Path $OutputRoot "skills"
Ensure-Directory $skillsOutput

$commandFiles = Get-ChildItem -LiteralPath (Join-Path $SourceRoot "commands") -File
$agentFiles = Get-ChildItem -LiteralPath (Join-Path $SourceRoot "agents") -File
$docFiles = Get-ChildItem -LiteralPath (Join-Path $SourceRoot "docs") -File
$hookFiles = Get-ChildItem -LiteralPath (Join-Path $SourceRoot "hooks") -File
$referenceFiles = Get-ChildItem -LiteralPath (Join-Path $SourceRoot "references") -File

$agentSkillMap = @{
    "code-review-and-quality" = @("code-reviewer.md")
    "test-driven-development" = @("test-engineer.md")
    "security-and-hardening" = @("security-auditor.md")
}

$hookSkillMap = @{
    "using-agent-skills" = @("hooks.json", "session-start.sh")
    "code-simplification" = @("simplify-ignore.sh", "simplify-ignore-test.sh", "SIMPLIFY-IGNORE.md")
}

$commandAliases = @{
    "spec-driven-development" = @("spec")
    "planning-and-task-breakdown" = @("plan")
    "incremental-implementation" = @("build")
    "test-driven-development" = @("test")
    "code-review-and-quality" = @("review")
    "shipping-and-launch" = @("ship")
    "code-simplification" = @("code-simplify")
}

$allSkillNames = Get-ChildItem -LiteralPath $skillsSource -Directory | Select-Object -ExpandProperty Name | Sort-Object
$allDocs = $docFiles | Select-Object -ExpandProperty FullName
$manifest = [ordered]@{}

foreach ($skillName in $allSkillNames) {
    $sourceSkillDir = Join-Path $skillsSource $skillName
    $targetSkillDir = Join-Path $skillsOutput $skillName

    Copy-Item -LiteralPath $sourceSkillDir -Destination $targetSkillDir -Recurse

    $skillFile = Join-Path $sourceSkillDir "SKILL.md"
    $skillText = Get-FileText $skillFile
    $associations = @{}

    $mentionedReferences = [regex]::Matches($skillText, 'references/([A-Za-z0-9._-]+)') |
        ForEach-Object { Join-Path (Join-Path $SourceRoot "references") $_.Groups[1].Value }
    Add-RelativeMatches -Map $associations -Bucket "references" -Matches $mentionedReferences

    $commandsForSkill = New-Object System.Collections.Generic.List[string]
    foreach ($commandFile in $commandFiles) {
        $commandText = Get-FileText $commandFile.FullName
        if ($commandText -match [regex]::Escape($skillName)) {
            $commandsForSkill.Add($commandFile.FullName)
        }
    }
    if ($commandAliases.ContainsKey($skillName)) {
        foreach ($alias in $commandAliases[$skillName]) {
            $aliasFile = Join-Path (Join-Path $SourceRoot "commands") ($alias + ".md")
            if (Test-Path -LiteralPath $aliasFile) {
                $commandsForSkill.Add($aliasFile)
            }
        }
    }
    Add-RelativeMatches -Map $associations -Bucket "commands" -Matches $commandsForSkill

    $docsForSkill = New-Object System.Collections.Generic.List[string]
    foreach ($docFile in $docFiles) {
        $docText = Get-FileText $docFile.FullName
        if ($docText -match [regex]::Escape($skillName)) {
            $docsForSkill.Add($docFile.FullName)
        }
    }
    if ($skillName -eq "using-agent-skills") {
        $docsForSkill.Add((Join-Path $SourceRoot "docs/getting-started.md"))
        $docsForSkill.Add((Join-Path $SourceRoot "docs/opencode-setup.md"))
        $docsForSkill.Add((Join-Path $SourceRoot "docs/skill-anatomy.md"))
    }
    Add-RelativeMatches -Map $associations -Bucket "docs" -Matches $docsForSkill

    if ($agentSkillMap.ContainsKey($skillName)) {
        $agentMatches = foreach ($agentName in $agentSkillMap[$skillName]) {
            Join-Path (Join-Path $SourceRoot "agents") $agentName
        }
        Add-RelativeMatches -Map $associations -Bucket "agents" -Matches $agentMatches
    }

    if ($hookSkillMap.ContainsKey($skillName)) {
        $hookMatches = foreach ($hookName in $hookSkillMap[$skillName]) {
            Join-Path (Join-Path $SourceRoot "hooks") $hookName
        }
        Add-RelativeMatches -Map $associations -Bucket "hooks" -Matches $hookMatches
    }

    Copy-FilesIntoBucket -Files $associations["agents"] -BucketName "agents" -SkillOutputDir $targetSkillDir -SourceRoot $SourceRoot
    Copy-FilesIntoBucket -Files $associations["commands"] -BucketName "commands" -SkillOutputDir $targetSkillDir -SourceRoot $SourceRoot
    Copy-FilesIntoBucket -Files $associations["docs"] -BucketName "docs" -SkillOutputDir $targetSkillDir -SourceRoot $SourceRoot
    Copy-FilesIntoBucket -Files $associations["hooks"] -BucketName "hooks" -SkillOutputDir $targetSkillDir -SourceRoot $SourceRoot
    Copy-FilesIntoBucket -Files $associations["references"] -BucketName "references" -SkillOutputDir $targetSkillDir -SourceRoot $SourceRoot

    $companionLines = New-Object System.Collections.Generic.List[string]
    $companionLines.Add("")
    $companionLines.Add("## Codex Companion Files")
    $companionLines.Add("")
    $companionLines.Add("This rebuilt skill bundles related local resources so Codex can load them from the same skill directory when needed.")
    $companionLines.Add("")

    foreach ($bucket in @("agents", "commands", "docs", "hooks", "references")) {
        if ($associations.ContainsKey($bucket) -and $associations[$bucket].Count -gt 0) {
            $companionLines.Add("### $bucket")
            foreach ($file in ($associations[$bucket] | Sort-Object -Unique)) {
                $relative = $file.Substring($SourceRoot.Length).TrimStart('\', '/')
                $name = ($relative -split '[\\/]')[-1]
                $companionLines.Add(('- `./{0}/{1}`' -f $bucket, $name))
            }
            $companionLines.Add("")
        }
    }

    $targetSkillFile = Join-Path $targetSkillDir "SKILL.md"
    Add-Content -LiteralPath $targetSkillFile -Value ($companionLines -join [Environment]::NewLine)

    $manifest[$skillName] = [ordered]@{
        agents = @(Get-AssociationLeafNames -Map $associations -Bucket "agents")
        commands = @(Get-AssociationLeafNames -Map $associations -Bucket "commands")
        docs = @(Get-AssociationLeafNames -Map $associations -Bucket "docs")
        hooks = @(Get-AssociationLeafNames -Map $associations -Bucket "hooks")
        references = @(Get-AssociationLeafNames -Map $associations -Bucket "references")
    }
}

$manifestPath = Join-Path $OutputRoot "skill-manifest.json"
$manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath

$pluginRoot = Join-Path (Join-Path $OutputRoot "plugin") $PluginName
$pluginSkillsDir = Join-Path $pluginRoot "skills"
$pluginScriptsDir = Join-Path $pluginRoot "scripts"

Ensure-Directory $pluginSkillsDir
Ensure-Directory $pluginScriptsDir
Ensure-Directory (Join-Path $pluginRoot ".codex-plugin")

Get-ChildItem -LiteralPath $skillsOutput | Copy-Item -Destination $pluginSkillsDir -Recurse -Force
Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $pluginRoot "skill-manifest.json") -Force

$pluginJson = [ordered]@{
    name = $PluginName
    version = "0.1.0"
    description = "Codex-ready engineering lifecycle plugin rebuilt from raw agent workflow materials."
    author = [ordered]@{
        name = "sudongpeng"
        email = "suxiaopo137@foxmail.com"
        url = "https://github.com/addyosmani/agent-skills"
    }
    homepage = "https://github.com/SuDeeParke/Engineering-workflow"
    repository = "https://github.com/SuDeeParke/Engineering-workflow"
    license = "MIT"
    keywords = @("codex", "plugin", "skills", "engineering", "lifecycle")
    skills = "./skills/"
    hooks = "./hooks.json"
    interface = [ordered]@{
        displayName = $pluginDisplayName
        shortDescription = "Engineering lifecycle skills packaged for Codex."
        longDescription = "A local Codex plugin that bundles rebuilt engineering lifecycle skills with companion agents, commands, docs, hooks, and references from raw materials."
        developerName = "Local Workspace Build"
        category = "Productivity"
        capabilities = @("Interactive", "Read", "Write")
        websiteURL = "https://github.com/SuDeeParke/Engineering-workflow"
        privacyPolicyURL = "https://openai.com/policies/row-privacy-policy/"
        termsOfServiceURL = "https://openai.com/policies/row-terms-of-use/"
        defaultPrompt = @(
            "Start with the right engineering lifecycle skill for this task",
            "Use define, plan, build, verify, review, and ship in sequence",
            "Load the matching skill before implementing changes"
        )
        brandColor = "#2563EB"
        screenshots = @()
    }
}

Write-JsonFile -Path (Join-Path $pluginRoot ".codex-plugin/plugin.json") -Payload $pluginJson

$hooksJson = [ordered]@{
    hooks = [ordered]@{
        SessionStart = @(
            [ordered]@{
                hooks = @(
                    [ordered]@{
                        type = "command"
                        command = "node ./scripts/session-start.mjs"
                    }
                )
            }
        )
        PostToolUse = @(
            [ordered]@{
                matcher = "Write|Edit"
                hooks = @(
                    [ordered]@{
                        type = "command"
                        command = "node ./scripts/post-tool-use.mjs"
                    }
                )
            }
        )
    }
}

Write-JsonFile -Path (Join-Path $pluginRoot "hooks.json") -Payload $hooksJson

$sessionScript = @"
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const pluginRoot = path.dirname(scriptDir);
const metaSkill = path.join(pluginRoot, "skills", "using-agent-skills", "SKILL.md");

if (!fs.existsSync(metaSkill)) {
  process.stdout.write(
    JSON.stringify({
      priority: "INFO",
      message:
        "${PluginName}: using-agent-skills not found. Skills are still available under ./skills/.",
    }),
  );
  process.exit(0);
}

const content = fs.readFileSync(metaSkill, "utf8");
const message =
  "$PluginName loaded. Start with the skill discovery flow before implementing.\n\n" +
  content;

process.stdout.write(
  JSON.stringify({
    priority: "IMPORTANT",
    message,
  }),
);
"@
Set-Content -LiteralPath (Join-Path $pluginScriptsDir "session-start.mjs") -Value $sessionScript

$postToolUseScript = @"
process.stdout.write(
  "[$PluginName] PostToolUse triggered after Write/Edit. Before finalizing, run the relevant verification: test-driven-development for behavior changes, debugging-and-error-recovery for failures, and code-review-and-quality before handoff.\n",
);
"@
Set-Content -LiteralPath (Join-Path $pluginScriptsDir "post-tool-use.mjs") -Value $postToolUseScript

$testPluginHooksScript = @"
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const pluginRoot = path.dirname(scriptDir);
const hooksPath = path.join(pluginRoot, "hooks.json");
const sessionHookScript = path.join(pluginRoot, "scripts", "session-start.mjs");
const postHookScript = path.join(pluginRoot, "scripts", "post-tool-use.mjs");

assert.ok(fs.existsSync(hooksPath), "hooks.json is missing.");

const hooksConfig = JSON.parse(fs.readFileSync(hooksPath, "utf8"));
assert.ok(hooksConfig.hooks.SessionStart, "SessionStart hook is missing.");
assert.ok(hooksConfig.hooks.PostToolUse, "PostToolUse hook is missing.");

const sessionHook = hooksConfig.hooks.SessionStart[0];
const sessionCommand = sessionHook.hooks[0].command;
assert.equal(sessionCommand, "node ./scripts/session-start.mjs", "Unexpected SessionStart command.");
assert.ok(fs.existsSync(sessionHookScript), "SessionStart script is missing.");

const postHook = hooksConfig.hooks.PostToolUse[0];
assert.equal(postHook.matcher, "Write|Edit", "PostToolUse matcher must be Write|Edit.");
const postCommand = postHook.hooks[0].command;
assert.equal(postCommand, "node ./scripts/post-tool-use.mjs", "Unexpected PostToolUse command.");
assert.ok(fs.existsSync(postHookScript), "PostToolUse script is missing.");

const sessionOutput = execFileSync("node", [sessionHookScript], { encoding: "utf8" });
const sessionPayload = JSON.parse(sessionOutput);
assert.equal(sessionPayload.priority, "IMPORTANT", "SessionStart script did not emit expected priority.");
assert.match(sessionPayload.message, /using-agent-skills/, "SessionStart script did not emit the meta-skill.");

const postOutput = execFileSync("node", [postHookScript], { encoding: "utf8" });
assert.match(
  postOutput,
  /PostToolUse triggered after Write\/Edit/,
  "PostToolUse script did not emit the expected message.",
);

console.log("plugin hooks test passed");
"@
Set-Content -LiteralPath (Join-Path $pluginScriptsDir "test-plugin-hooks.mjs") -Value $testPluginHooksScript

$pluginReadme = @"
# $pluginDisplayName Plugin

This folder is a generated local Codex plugin. It packages the rebuilt skills from `output/skills` into a plugin layout under `output/plugin/$PluginName`.

## Contents

- `.codex-plugin/plugin.json` - plugin manifest
- `hooks.json` - plugin hook registration
- `scripts/session-start.mjs` - cross-platform session-start hook script
- `scripts/post-tool-use.mjs` - cross-platform post-tool-use hook script
- `scripts/test-plugin-hooks.mjs` - cross-platform hook self-test
- `skills/` - rebuilt Codex-compatible skill directories
- `skill-manifest.json` - summary of bundled companion files

## Hook behavior

This generated plugin auto-registers two conservative hooks:

- `SessionStart` - injects `skills/using-agent-skills/SKILL.md` at the start of a session
- `PostToolUse` with `Write|Edit` matcher - prints a verification reminder after file writes or edits

The more complex `code-simplification` helper scripts remain bundled inside the skill directories, but they are not auto-registered at plugin level because they still need Codex-specific payload handling before they are safe to enable globally.

## Cross-platform runtime

Plugin-level hooks use `node` so the same hook commands can run on macOS, Linux, and Windows without depending on `bash` or `pwsh`.

Run the self-test from the plugin root or repository root with:

```bash
node output/plugin/$PluginName/scripts/test-plugin-hooks.mjs
```

## Notes

- This plugin is generated only. It does not install itself.
- No changes were made to `~/.codex`, environment variables, or plugin marketplaces.
- If you want to install it later, point Codex at this plugin directory or move it into your local Codex plugin catalog.
"@
Set-Content -LiteralPath (Join-Path $pluginRoot "README.md") -Value $pluginReadme

$specDir = Join-Path $OutputRoot "_meta"
Ensure-Directory $specDir

$specText = @"
# Spec: Rebuild raw skills and package a Codex plugin

## Objective
Rebuild every skill under raw/skills into output/skills while preserving skill names, make each rebuilt skill self-contained for Codex usage, and package the result into a Codex plugin named $PluginName.

## Success Criteria
- Every raw skill exists in output/skills with the same directory name.
- Original skill contents are preserved.
- Related agents, commands, docs, hooks, and references are copied into the rebuilt skill directory when applicable.
- Each rebuilt SKILL.md includes a Codex companion section that points to those local resources.
- A manifest is emitted to summarize associations.
- A Codex plugin is emitted under output/plugin/$PluginName with a valid plugin manifest, plugin-level hooks, bundled skills, and hook self-test scripts.
"@

$planText = @"
# Plan: Rebuild raw skills and package a Codex plugin

## Task 1
Implement a rebuild script that copies raw/skills into output/skills without changing skill names.

## Task 2
Associate each skill with related agents, commands, docs, hooks, and references using repository scans plus explicit mappings where the repository encodes convention rather than inline references.

## Task 3
Augment each rebuilt SKILL.md with a Codex companion section and write a manifest for verification.

## Task 4
Package the rebuilt skills into output/plugin/$PluginName with Codex-compatible manifest and hooks.

## Task 5
Run the rebuild and verify the resulting structure with scripted checks.
"@

Set-Content -LiteralPath (Join-Path $specDir "SPEC.md") -Value $specText
Set-Content -LiteralPath (Join-Path $specDir "PLAN.md") -Value $planText
