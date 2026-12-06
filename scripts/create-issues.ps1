<#
  Creates one GitHub issue per user story in docs/user-stories.md.

  Usage (from anywhere, script finds the repo root itself):
    powershell -ExecutionPolicy Bypass -File scripts\create-issues.ps1 -DryRun   # preview only
    powershell -ExecutionPolicy Bypass -File scripts\create-issues.ps1           # create issues

  Safe to re-run: stories whose ID (for example US-AUTH-01) already appears
  in an existing issue title are skipped.
#>
param([switch]$DryRun)

$ErrorActionPreference = "Stop"

# Run inside the repo root so `gh` targets the right repository.
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

$storyFile = Join-Path $root "docs\user-stories.md"
$lines = Get-Content $storyFile -Encoding UTF8

# Story code -> label name (labels were created as "epic:<name>")
$epicLabel = @{
    AUTH = "auth"; TKT = "ticket"; COM = "comments"; SLA = "sla"; TRI = "triage"
    KB = "kb"; RAG = "rag"; DUP = "duplicates"; EVAL = "eval"; ADM = "admin"; NOT = "notifications"
}

# First week of a story -> roadmap milestone
function Get-Milestone([string]$week) {
    switch ($week) {
        "3"       { "M2: Secure core" }
        { $_ -in "4", "5" }  { "M3: Working helpdesk" }
        { $_ -in "6", "7" }  { "M4: AI triage" }
        { $_ -in "8", "9" }  { "M5: RAG" }
        "10"      { "M6: Complete MVP" }
        "stretch" { "Stretch" }
        default   { throw "No milestone for week '$week'" }
    }
}

# ---------- 1. Parse the markdown into story objects ----------
$headingPattern = '^### (US-([A-Z]+)-\d+): (.+) \((Must|Should), (?:Week (\d+)(?: to \d+)?|(Stretch))\)$'
$stories = @()
$current = $null

foreach ($line in $lines) {
    if ($line -match $headingPattern) {
        $week = if ($Matches[5]) { $Matches[5] } else { "stretch" }
        $current = [pscustomobject]@{
            Id        = $Matches[1]
            Code      = $Matches[2]
            Title     = $Matches[3]
            Priority  = $Matches[4].ToLower()
            Week      = $week
            Story     = ""
            Criteria  = New-Object System.Collections.Generic.List[string]
        }
        $stories += $current
        continue
    }
    # A new section, divider or epic ends the current story.
    if ($line -match '^(## |### |---)') { $current = $null; continue }
    if ($null -eq $current) { continue }

    if ($line -match '^As an? ') { $current.Story = $line }
    elseif ($line -match '^- (.+)$') { $current.Criteria.Add($Matches[1]) }
}

Write-Host "Parsed $($stories.Count) stories from $storyFile"

# ---------- 2. Find issues that already exist ----------
$existingTitles = @()
if (-not $DryRun) {
    $json = gh issue list --state all --limit 500 --json title
    $existingTitles = (($json | Out-String) | ConvertFrom-Json) | ForEach-Object { $_.title }
}

# ---------- 2b. Preflight: labels and milestones must already exist ----------
$haveLabels = (gh label list --limit 200 --json name | Out-String | ConvertFrom-Json) | ForEach-Object { $_.name }
$haveMilestones = (gh api "repos/{owner}/{repo}/milestones?state=all&per_page=100" | Out-String | ConvertFrom-Json) | ForEach-Object { $_.title }

$missing = @()
foreach ($s in $stories) {
    foreach ($l in @("epic:$($epicLabel[$s.Code])", $s.Priority, "week-$($s.Week)")) {
        if ($haveLabels -notcontains $l) { $missing += "label: $l" }
    }
    $m = Get-Milestone $s.Week
    if ($haveMilestones -notcontains $m) { $missing += "milestone: $m" }
}
$missing = $missing | Sort-Object -Unique
if ($missing.Count -gt 0) {
    Write-Host "Cannot continue. These do not exist on GitHub yet:" -ForegroundColor Red
    $missing | ForEach-Object { Write-Host "  $_" }
    throw "Create the missing labels/milestones first, then run again."
}
Write-Host "Preflight OK: all labels and milestones exist."

# ---------- 3. Create one issue per story ----------
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
$created = 0
$skipped = 0

foreach ($s in $stories) {
    $title     = "$($s.Id): $($s.Title)"
    $milestone = Get-Milestone $s.Week
    $labels    = @("epic:$($epicLabel[$s.Code])", $s.Priority, "week-$($s.Week)")

    if ($existingTitles | Where-Object { $_ -like "$($s.Id):*" }) {
        Write-Host "SKIP    $title (already exists)"
        $skipped++
        continue
    }

    $criteriaText = ($s.Criteria | ForEach-Object { "- [ ] $_" }) -join "`n"
    $body = @"
## User story
$($s.Story)

## Acceptance criteria
$criteriaText

---
Source: ``docs/user-stories.md`` ($($s.Id)). Priority: **$($s.Priority)**.
"@

    if ($DryRun) {
        Write-Host "DRY-RUN $title | $($labels -join ', ') | $milestone | $($s.Criteria.Count) criteria"
        continue
    }

    # Body goes through a temp file so quotes and backticks cannot break the command.
    $tmp = Join-Path $env:TEMP "triagely-issue-body.md"
    [System.IO.File]::WriteAllText($tmp, $body, $utf8NoBom)

    gh issue create --title $title --body-file $tmp `
        --label $labels[0] --label $labels[1] --label $labels[2] `
        --milestone $milestone | Out-Null

    if ($LASTEXITCODE -ne 0) { throw "gh failed for $title (exit code $LASTEXITCODE). Stopping." }

    Write-Host "CREATED $title"
    $created++
    Start-Sleep -Seconds 2   # be gentle with GitHub's secondary rate limit
}

Write-Host ""
if ($DryRun) { Write-Host "Dry run finished. Nothing was created." }
else { Write-Host "Done. Created: $created, skipped: $skipped." }
