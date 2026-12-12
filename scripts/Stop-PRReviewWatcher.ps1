[CmdletBinding()]
param(
    [ValidateRange(1, 2147483647)]
    [int] $PullRequestNumber = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$repoRoot = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repoRoot) { throw "Run this script inside a Git checkout." }
$pidFile = Join-Path $repoRoot ".codex/workflow/pr-review-watcher-$PullRequestNumber.pid"
if (-not (Test-Path -LiteralPath $pidFile)) { Write-Host "No watcher PID file for PR #$PullRequestNumber."; exit 0 }
$watcherId = [int](Get-Content -LiteralPath $pidFile -Raw)
Stop-Process -Id $watcherId -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $pidFile -Force
Write-Host "Stopped watcher for PR #$PullRequestNumber."
