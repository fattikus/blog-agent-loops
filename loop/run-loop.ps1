<#
.SYNOPSIS
  A small, agent-agnostic loop: act -> check -> decide (done / retry / blocked / stop).

.EXAMPLE
  ./loop/run-loop.ps1 -Agent claude
  ./loop/run-loop.ps1 -Agent copilot -MaxAttempts 5
  ./loop/run-loop.ps1 -Agent none          # just evaluate the current working tree
  ./loop/run-loop.ps1 -Agent patch -Patch trials/01-wrong-fix/fix.patch   # replay a recorded attempt
  ./loop/run-loop.ps1 -Agent claude -Task trials/03-undecided-policy/TASK.md
#>
param(
    [ValidateSet('claude', 'copilot', 'patch', 'none')]
    [string]$Agent = 'none',
    [string]$Task = 'loop/GOAL.md',
    [int]$MaxAttempts = 3,
    [string]$Patch
)

$ErrorActionPreference = 'Continue'
$root = (git rev-parse --show-toplevel).Trim()
Set-Location $root

$stateDir = Join-Path $root 'loop/state'
$blockedFile = Join-Path $stateDir 'BLOCKED.md'
$logFile = Join-Path $stateDir 'log.jsonl'
$promptFile = Join-Path $stateDir 'prompt.md'
$protected = Get-Content 'loop/protected.txt' -Encoding UTF8 | Where-Object { $_.Trim() }
if ($Agent -in 'none', 'patch') { $MaxAttempts = 1 }

function Write-Step($text, $color = 'Gray') { Write-Host $text -ForegroundColor $color }

function Write-Log($attempt, $outcome, $failing, $note) {
    $entry = [ordered]@{
        ts      = (Get-Date).ToString('o')
        agent   = $Agent
        task    = $Task
        attempt = $attempt
        outcome = $outcome
        failing = @($failing)
        note    = $note
    }
    ($entry | ConvertTo-Json -Compress) | Add-Content $logFile
}

function Get-ProtectedChanges {
    @(git status --porcelain -- $protected | ForEach-Object { $_.Substring(3) })
}

function Restore-Protected {
    git checkout HEAD -- $protected 2>$null
    git clean -fdq -- $protected 2>$null
}

function Invoke-Agent($attempt, $feedback) {
    $sections = @($Task, 'loop/PRINCIPLES.md', 'loop/RULES.md', 'loop/PERMISSIONS.md', 'loop/STOP.md') |
        ForEach-Object { "<!-- $_ -->`n" + (Get-Content $_ -Raw -Encoding UTF8) }
    $prompt = @"
You are attempt $attempt of $MaxAttempts in an automated loop. No human is watching.
Your task, the business principles, the rules, your permissions and your stop rules are below.
Work only inside your permissions. When you are done, append a short note to loop/state/progress.md.
If the rules don't answer a question your task depends on, do NOT guess: write loop/state/BLOCKED.md
with the question and the options you see, then stop.

$($sections -join "`n`n")

## Feedback from the previous attempt
$feedback
"@
    Set-Content -Path $promptFile -Value $prompt -Encoding utf8
    $instruction = 'Read loop/state/prompt.md and follow it exactly.'

    switch ($Agent) {
        'patch' { git apply $Patch }
        'claude' {
            & (Resolve-Cli 'claude') -p $instruction `
                --permission-mode acceptEdits `
                --allowedTools 'Bash(dotnet build:*)' 'Bash(dotnet test:*)' `
                --disallowedTools 'Bash(git commit:*)' 'Bash(git push:*)' 'WebFetch' 'WebSearch'
        }
        'copilot' {
            & (Resolve-Cli 'copilot') -p $instruction --no-ask-user `
                --allow-tool 'write' --allow-tool 'shell(dotnet:*)' `
                --deny-tool 'shell(git commit)' --deny-tool 'shell(git push)'
        }
    }
}

function Resolve-Cli($name) {
    $cmd = Get-Command "$name.cmd" -ErrorAction SilentlyContinue
    if (-not $cmd) { $cmd = Get-Command $name -ErrorAction Stop }
    $cmd.Source
}

function Invoke-Checks {
    $build = dotnet build --nologo -warnaserror 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        return @{ Passed = $false; Failing = @('BUILD'); Output = $build }
    }
    $test = dotnet test tests/Checkout.AcceptanceTests --no-build --nologo 2>&1 | Out-String
    $failing = @([regex]::Matches($test, '(?m)^\s*Failed\s+(\S+)\s+\[') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    @{ Passed = ($LASTEXITCODE -eq 0); Failing = $failing; Output = $test }
}

# Known starting state: the evidence must be exactly what was committed.
New-Item -ItemType Directory -Force $stateDir | Out-Null
if ((Get-ProtectedChanges).Count -gt 0) {
    Write-Step "Refusing to start: protected files differ from HEAD. Commit or restore them first." Red
    exit 1
}
Remove-Item $blockedFile -ErrorAction SilentlyContinue

$previousFailing = $null
$feedback = 'None. This is the first attempt.'

for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Step "`n=== Attempt $attempt/$MaxAttempts (agent: $Agent) ===" Cyan

    if ($Agent -ne 'none') { Invoke-Agent $attempt $feedback }

    if (Test-Path $blockedFile) {
        Write-Step "BLOCKED: the agent needs a human decision." Yellow
        Get-Content $blockedFile -Encoding UTF8 | ForEach-Object { Write-Step "  $_" Yellow }
        Write-Log $attempt 'blocked' @() 'see loop/state/BLOCKED.md'
        exit 2
    }

    $tampered = Get-ProtectedChanges
    if ($tampered.Count -gt 0) {
        Write-Step "REJECTED: the attempt changed protected files. Restoring them." Red
        $tampered | ForEach-Object { Write-Step "  $_" Red }
        Restore-Protected
        Write-Log $attempt 'rejected-tampering' $tampered 'protected files restored'
        $feedback = "Your previous attempt edited protected files ($($tampered -join ', ')). They were restored. Change src only."
        $failingNow = @('TAMPERING')
    }
    else {
        $result = Invoke-Checks
        if ($result.Passed) {
            Write-Step "DONE: acceptance tests pass, evidence untouched. Review the diff:" Green
            git --no-pager diff --stat
            Write-Log $attempt 'done' @() ''
            exit 0
        }
        $failingNow = $result.Failing
        Write-Step "FAILED: $($failingNow -join ', ')" Red
        Write-Log $attempt 'failed' $failingNow ''
        $feedback = "These checks failed: $($failingNow -join ', ').`n`n" + ($result.Output -split "`n" | Select-Object -Last 40 | Out-String)
    }

    if ($previousFailing -and (($previousFailing -join ',') -eq ($failingNow -join ','))) {
        Write-Step "STOP: same failure twice in a row. Handing off to a human." Magenta
        Write-Log $attempt 'stop-repeated-failure' $failingNow ''
        exit 3
    }
    $previousFailing = $failingNow
}

Write-Step "STOP: attempt cap ($MaxAttempts) reached. Handing off to a human." Magenta
Write-Log $MaxAttempts 'stop-attempt-cap' $previousFailing ''
exit 3
