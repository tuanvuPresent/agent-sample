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

$taskName = "Codex-PRReviewWatcher-$PullRequestNumber"
$watchScript = Join-Path $repoRoot "scripts/Watch-PRReview.ps1"
$powerShell = Join-Path $PSHOME "pwsh.exe"
$codexCommand = Get-Command codex -ErrorAction SilentlyContinue
if ($codexCommand) { $codexExecutable = $codexCommand.Source }
else {
    $codexCandidate = Get-ChildItem -Path (Join-Path $env:ProgramFiles "WindowsApps/OpenAI.Codex_*_x64__*/app/resources/codex.exe") -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($codexCandidate) { $codexExecutable = $codexCandidate.FullName }
}
if (-not $codexExecutable) { throw "Codex CLI could not be located. Add it to PATH before starting the watcher." }
$arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$watchScript`" -PullRequestNumber $PullRequestNumber -CodexExecutable `"$codexExecutable`" -TrustProjectConfig"
$action = New-ScheduledTaskAction -Execute $powerShell -Argument $arguments -WorkingDirectory $repoRoot
$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description "Watch PR #$PullRequestNumber reviews and run gated automated fixes." -Force | Out-Null
Start-ScheduledTask -TaskName $taskName
Write-Host "Installed and started scheduled watcher '$taskName'. It will restart at sign-in."
Write-Host "Log: $(Join-Path $repoRoot ".codex/workflow/pr-review-watcher-$PullRequestNumber.log")"
