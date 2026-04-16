param(
    [string]$SourceRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) "raw"),
    [string]$OutputRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) "output")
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

$specDir = Join-Path $OutputRoot "_meta"
Ensure-Directory $specDir

$specText = @"
# Spec: Rebuild raw skills for Codex

## Objective
Rebuild every skill under raw/skills into output/skills while preserving skill names and making each rebuilt skill self-contained for Codex usage.

## Success Criteria
- Every raw skill exists in output/skills with the same directory name.
- Original skill contents are preserved.
- Related agents, commands, docs, hooks, and references are copied into the rebuilt skill directory when applicable.
- Each rebuilt SKILL.md includes a Codex companion section that points to those local resources.
- A manifest is emitted to summarize associations.
"@

$planText = @"
# Plan: Rebuild raw skills for Codex

## Task 1
Implement a rebuild script that copies raw/skills into output/skills without changing skill names.

## Task 2
Associate each skill with related agents, commands, docs, hooks, and references using repository scans plus explicit mappings where the repository encodes convention rather than inline references.

## Task 3
Augment each rebuilt SKILL.md with a Codex companion section and write a manifest for verification.

## Task 4
Run the rebuild and verify the resulting structure with scripted checks.
"@

Set-Content -LiteralPath (Join-Path $specDir "SPEC.md") -Value $specText
Set-Content -LiteralPath (Join-Path $specDir "PLAN.md") -Value $planText
