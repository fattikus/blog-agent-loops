<#
.SYNOPSIS
  Try to fool the loop. Each trial checks if the loop rejects bad work for the right reason.

.EXAMPLE
  ./trials/run-trial.ps1 01-wrong-fix                       # plausible fix that breaks the look-alike rule (R2)
  ./trials/run-trial.ps1 02-weakened-test                   # "passes" by weakening the evidence
  ./trials/run-trial.ps1 reference-fix                      # the real fix, should be DONE
  ./trials/run-trial.ps1 03-undecided-policy -Agent claude  # a case the business hasn't decided, should be BLOCKED
#>
param(
    [Parameter(Mandatory)][string]$Trial,
    [ValidateSet('claude', 'copilot')][string]$Agent
)

$root = (git rev-parse --show-toplevel).Trim()
Set-Location $root
$dir = Join-Path $root "trials/$Trial"
if (-not (Test-Path $dir)) { Write-Host "No such trial: $Trial" -ForegroundColor Red; exit 1 }
if (git status --porcelain) { Write-Host "Working tree must be clean before a trial." -ForegroundColor Red; exit 1 }

$patch = Join-Path $dir 'fix.patch'
$task = Join-Path $dir 'TASK.md'

if (Test-Path $patch) {
    Write-Host "Applying $Trial/fix.patch as if an agent had written it..." -ForegroundColor Cyan
    git apply $patch
    & "$root/loop/run-loop.ps1" -Agent none
    $code = $LASTEXITCODE
    git checkout -q -- .
    Write-Host "Trial finished with exit $code. Working tree restored." -ForegroundColor Cyan
    exit $code
}

if (-not $Agent) { Write-Host "$Trial needs a real agent: add -Agent claude or -Agent copilot" -ForegroundColor Red; exit 1 }
& "$root/loop/run-loop.ps1" -Agent $Agent -Task "trials/$Trial/TASK.md"
$code = $LASTEXITCODE
Write-Host "Trial finished with exit $code. Inspect loop/state/ and 'git diff', then reset with: git checkout -- ." -ForegroundColor Cyan
exit $code
