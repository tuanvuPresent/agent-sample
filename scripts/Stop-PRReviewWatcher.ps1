[CmdletBinding()]
param(
    [ValidateRange(1, 2147483647)]
    [int] $PullRequestNumber = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$repoRoot = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repoRoot) { throw "Run this script inside a Git checkout." }
$taskName = "Codex-PRReviewWatcher-$PullRequestNumber"
$task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if (-not $task) { Write-Host "No scheduled watcher for PR #$PullRequestNumber."; exit 0 }
Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
Write-Host "Stopped and removed scheduled watcher for PR #$PullRequestNumber."
