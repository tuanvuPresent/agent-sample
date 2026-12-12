[CmdletBinding()]
param(
    [ValidateRange(1, 2147483647)]
    [int] $PullRequestNumber = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$repoRoot = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repoRoot) { throw "Run this script inside a Git checkout." }
Set-Location $repoRoot

$stateDir = Join-Path $repoRoot ".codex/workflow"
New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
$pidFile = Join-Path $stateDir "pr-review-watcher-$PullRequestNumber.pid"
if (Test-Path -LiteralPath $pidFile) {
    $existingId = [int](Get-Content -LiteralPath $pidFile -Raw)
    if (Get-Process -Id $existingId -ErrorAction SilentlyContinue) {
        Write-Host "PR #$PullRequestNumber watcher is already running (PID $existingId)."
        exit 0
    }
    Remove-Item -LiteralPath $pidFile -Force
}

$watchScript = Join-Path $repoRoot "scripts/Watch-PRReview.ps1"
$stdoutLog = Join-Path $stateDir "pr-review-watcher-$PullRequestNumber.log"
$stderrLog = Join-Path $stateDir "pr-review-watcher-$PullRequestNumber-error.log"
$arguments = "-ExecutionPolicy Bypass -NoProfile -File `"$watchScript`" -PullRequestNumber $PullRequestNumber -TrustProjectConfig"
$process = Start-Process -FilePath "powershell.exe" -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog
Set-Content -LiteralPath $pidFile -Value $process.Id -Encoding ascii
Write-Host "Started hidden watcher for PR #$PullRequestNumber (PID $($process.Id))."
Write-Host "Log: $stdoutLog"
