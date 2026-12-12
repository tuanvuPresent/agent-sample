[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $Task,

    [string] $BaseBranch = "main",
    [switch] $TrustProjectConfig
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Stop-Workflow([string] $Message) {
    Write-Error "Workflow stopped: $Message"
    exit 1
}

function Invoke-CodexPhase([string] $Phase, [string] $Prompt, [string] $CompletionMarker) {
    Write-Host "`n=== $Phase ===" -ForegroundColor Cyan
    $codexArgs = @("exec", "--sandbox", "workspace-write")
    if ($TrustProjectConfig) { $codexArgs += "--trust" }
    $phaseOutput = & codex @codexArgs $Prompt
    $exitCode = $LASTEXITCODE
    if ($phaseOutput) { $phaseOutput | ForEach-Object { Write-Host $_ } }
    if ($exitCode -ne 0) { Stop-Workflow "Codex CLI phase '$Phase' exited with code $exitCode." }
    $result = $phaseOutput -join "`n"
    if ($result -notmatch [regex]::Escape($CompletionMarker)) { Stop-Workflow "$Phase handoff omitted required marker '$CompletionMarker'." }
    return $result
}

function Get-TrackedAndUntrackedPaths {
    $lines = & git status --porcelain --untracked-files=all
    if ($LASTEXITCODE -ne 0) { Stop-Workflow "Could not inspect Git status." }
    return @($lines | ForEach-Object {
        if ($_.Length -ge 4) { $_.Substring(3).Trim('"') }
    } | Where-Object { $_ })
}

function Test-PathIsWithin([string] $Path, [string] $Directory) {
    $fullPath = [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $Path))
    $fullDirectory = [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $Directory)).TrimEnd([System.IO.Path]::DirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    return $fullPath.StartsWith($fullDirectory, [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-IsTestPath([string] $Path) {
    return ($Path -match '(^|[/\\])tests?[/\\].*\.py$' -or
        $Path -match '(^|[/\\])test_[^/\\]+\.py$' -or
        $Path -match '(^|[/\\])[^/\\]+_test\.py$')
}

function Get-FileHashMap([string[]] $Paths) {
    $map = @{}
    foreach ($path in $Paths) {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $map[$path] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        }
    }
    return $map
}

$repoRoot = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repoRoot) { Stop-Workflow "Run this script from inside a Git repository. Initialize Git and configure a remote first." }
Set-Location $repoRoot

if (-not (Get-Command codex -ErrorAction SilentlyContinue)) { Stop-Workflow "Codex CLI ('codex') is not installed or not on PATH." }
if (-not (Get-Command python -ErrorAction SilentlyContinue)) { Stop-Workflow "Python is not installed or not on PATH." }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Stop-Workflow "GitHub CLI ('gh') is not installed or not on PATH." }
if (-not $TrustProjectConfig) { Stop-Workflow "Review and trust this checkout first, then rerun with -TrustProjectConfig to load repository-scoped agents." }

$null = & gh auth status 2>&1
if ($LASTEXITCODE -ne 0) { Stop-Workflow "GitHub CLI is not authenticated. Run 'gh auth login' first." }
$remotes = @(& git remote)
if ($LASTEXITCODE -ne 0 -or $remotes.Count -eq 0) { Stop-Workflow "No Git remote is configured." }
$pushRemote = if ($remotes -contains "origin") { "origin" } else { $remotes[0] }
$branch = (& git branch --show-current).Trim()
if ($LASTEXITCODE -ne 0 -or -not $branch) { Stop-Workflow "Could not determine the current Git branch." }
if ($branch -eq $BaseBranch) { Stop-Workflow "Switch to a task branch; refusing to work directly on base branch '$BaseBranch'." }
$initialPaths = @(Get-TrackedAndUntrackedPaths)
if ($initialPaths.Count -gt 0) { Stop-Workflow "Working tree is not clean. Commit or stash existing changes before running this workflow." }

$workflowDir = Join-Path $repoRoot ".codex/workflow"
New-Item -ItemType Directory -Force -Path $workflowDir | Out-Null
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$planFile = Join-Path $workflowDir "plan-$timestamp.md"
$testReport = Join-Path $workflowDir "test-engineer-$timestamp.md"
$reviewReport = Join-Path $workflowDir "review-$timestamp.md"

# BA is invoked first and may only prepare a plan. Human approval is required before any implementation agent runs.
$baPrompt = @"
Delegate this phase to exactly one custom subagent named 'ba'; do not prepare the plan yourself. Task:
$Task

Include a new Python test file under tests for the requested behavior; the script verifies that a new test file exists and is runnable.
Return its plan for human review. End with BA_PLAN_COMPLETE. Do not start implementation or call any other agent.
"@
$plan = Invoke-CodexPhase "Business Analyst plan" $baPrompt "BA_PLAN_COMPLETE"
if (-not $plan) { Stop-Workflow "BA returned an empty plan." }
Set-Content -LiteralPath $planFile -Value $plan -Encoding utf8
Write-Host "`nPlan saved to $planFile" -ForegroundColor Yellow
$planApproval = Read-Host "Review the plan above. Type APPROVE PLAN to continue"
if ($planApproval -cne "APPROVE PLAN") { Stop-Workflow "Plan was not approved; no Test Engineer or Developer phase was started." }

# Snapshot before Test Engineer. Developer is not invoked until the script proves a new runnable test exists.
$beforeTest = @(Get-TrackedAndUntrackedPaths)
$testPrompt = @"
Delegate this phase to exactly one custom subagent named 'test_engineer'; do not write tests yourself.
Task: $Task
Approved plan:
$plan

Create a new Python test file under tests that covers the task's acceptance criteria. Do not implement application code. Return changed paths, pytest collection result, and TEST_ENGINEER_COMPLETE.
"@
$testResult = Invoke-CodexPhase "Test Engineer" $testPrompt "TEST_ENGINEER_COMPLETE"
if (-not $testResult) { Stop-Workflow "Test Engineer returned no handoff." }
$afterTest = @(Get-TrackedAndUntrackedPaths)
$testStagePaths = @($afterTest | Where-Object { $_ -notin $beforeTest })
$nonTestChanges = @($testStagePaths | Where-Object { -not (Test-IsTestPath $_) })
if ($nonTestChanges.Count -gt 0) { Stop-Workflow "Test Engineer changed files outside test paths ($($nonTestChanges -join ', ')). Developer will not be called." }
$newTestPaths = @()
foreach ($path in $testStagePaths) {
    if (-not (Test-IsTestPath $path) -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $trackedPath = @(& git ls-files -- $path)
    if ($LASTEXITCODE -ne 0) { Stop-Workflow "Could not check whether '$path' is tracked." }
    if ($trackedPath.Count -eq 0) { $newTestPaths += $path }
}
if ($newTestPaths.Count -eq 0) { Stop-Workflow "No new Python test file was created. Developer will not be called." }
$pythonCommand = Get-Command python -ErrorAction SilentlyContinue
if (-not $pythonCommand) { Stop-Workflow "Python is unavailable; cannot check test collection." }
Write-Host "`n=== Collect Test Engineer tests ===" -ForegroundColor Cyan
$collectOutput = & python -m pytest --collect-only -q @newTestPaths 2>&1
$collectExitCode = $LASTEXITCODE
if ($collectOutput) { $collectOutput | ForEach-Object { Write-Host $_ } }
if ($collectExitCode -ne 0) { Stop-Workflow "New tests failed pytest collection. Developer will not be called." }
Write-Host "`n=== Execute Test Engineer tests before implementation ===" -ForegroundColor Cyan
$baselineOutput = & python -m pytest -q @newTestPaths 2>&1
$baselineExitCode = $LASTEXITCODE
if ($baselineOutput) { $baselineOutput | ForEach-Object { Write-Host $_ } }
$baselineText = $baselineOutput -join "`n"
if ($baselineExitCode -notin @(0, 1) -or $baselineText -match '(?i)error during collection' -or $baselineText -notmatch '\d+\s+(passed|failed|skipped|xfailed|xpassed)') {
    Stop-Workflow "New tests did not execute as a pytest test run. Developer will not be called."
}
$baselineStatus = if ($baselineExitCode -eq 0) { "passed" } else { "executed with expected pre-implementation test failures (pytest exit 1)" }
Set-Content -LiteralPath $testReport -Value ("New test paths:`n" + ($newTestPaths -join "`n") + "`n`nCollection output:`n" + ($collectOutput -join "`n") + "`n`nPre-implementation run ($baselineStatus):`n" + $baselineText + "`n`nAgent result:`n" + $testResult) -Encoding utf8
$testHashesBeforeDeveloper = Get-FileHashMap $newTestPaths
Write-Host "Test gate passed. New test files: $($newTestPaths -join ', ')" -ForegroundColor Green

$developerPrompt = @"
Delegate this phase to exactly one custom subagent named 'python_developer'.
Task: $Task
Approved plan:
$plan
New tests created and executed by Test Engineer (pre-implementation result may be red):
$($newTestPaths -join "`n")

Implement the request. Do not modify tests. Return changed paths, test results, and PYTHON_DEVELOPER_COMPLETE.
"@
$developerResult = Invoke-CodexPhase "Python Developer" $developerPrompt "PYTHON_DEVELOPER_COMPLETE"
if (-not $developerResult) { Stop-Workflow "Developer returned no handoff." }
foreach ($path in $newTestPaths) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $testHashesBeforeDeveloper[$path]) {
        Stop-Workflow "Developer changed or removed Test Engineer file '$path'. Reviewer and PR creation are blocked."
    }
}

Write-Host "`n=== Full test suite ===" -ForegroundColor Cyan
& python -m pytest -q
if ($LASTEXITCODE -ne 0) { Stop-Workflow "Tests failed after development. Reviewer and PR creation are blocked." }

$reviewPrompt = @"
Delegate this phase to exactly one custom subagent named 'code_reviewer'; do not review the work yourself.
Review the entire current Git diff for this task: $Task
Approved plan:
$plan
Tests passed after implementation. Do not edit files. Return prioritized findings with file/line evidence and CODE_REVIEWER_COMPLETE.
"@
$pathsBeforeReview = @(Get-TrackedAndUntrackedPaths)
$reviewResult = Invoke-CodexPhase "Code Reviewer" $reviewPrompt "CODE_REVIEWER_COMPLETE"
if (-not $reviewResult) { Stop-Workflow "Reviewer returned no handoff." }
$pathsAfterReview = @(Get-TrackedAndUntrackedPaths)
$reviewMutations = @($pathsAfterReview | Where-Object { $_ -notin $pathsBeforeReview }) + @($pathsBeforeReview | Where-Object { $_ -notin $pathsAfterReview })
if ($reviewMutations.Count -gt 0) { Stop-Workflow "Reviewer changed the working tree ($($reviewMutations -join ', ')). PR creation is blocked." }
Set-Content -LiteralPath $reviewReport -Value $reviewResult -Encoding utf8
if ($reviewResult -match '(?im)^\s*(P0|P1|critical|high)\b') { Stop-Workflow "Reviewer reported a high-severity finding. Fix and rerun the workflow before PR creation." }

$finalPaths = @(Get-TrackedAndUntrackedPaths | Where-Object { $_ -notlike ".codex/workflow/*" })
if ($finalPaths.Count -eq 0) { Stop-Workflow "No changes are available to include in a PR." }
Write-Host "Files included in the change:" -ForegroundColor Yellow
$finalPaths | ForEach-Object { Write-Host "  $_" }
$diff = & git diff --check
if ($LASTEXITCODE -ne 0) { Stop-Workflow "Git diff whitespace check failed." }

$slug = ($Task.ToLowerInvariant() -replace '[^a-z0-9]+', '-' -replace '(^-|-$)', '')
if (-not $slug) { $slug = "task" }
if ($slug.Length -gt 32) { $slug = $slug.Substring(0, 32).TrimEnd('-') }
$taskBranch = "agent/$timestamp-$slug"
& git switch -c $taskBranch
if ($LASTEXITCODE -ne 0) { Stop-Workflow "Could not create task branch '$taskBranch'." }
& git add --all
if ($LASTEXITCODE -ne 0) { Stop-Workflow "Could not stage reviewed changes." }
& git commit -m "feat: $Task"
if ($LASTEXITCODE -ne 0) { Stop-Workflow "Could not create the task commit." }
& git push --set-upstream $pushRemote $taskBranch
if ($LASTEXITCODE -ne 0) { Stop-Workflow "Could not push branch '$taskBranch'. Check the remote name and permissions." }
$prUrl = & gh pr create --base $BaseBranch --head $taskBranch --title $Task --body ("## Summary`n`nImplemented the approved task through the gated agent workflow.`n`n## Checks`n`n- Test Engineer added runnable tests before implementation.`n- `python -m pytest -q` passed after implementation.`n- Code Reviewer report: `.codex/workflow/review-$timestamp.md``n")
if ($LASTEXITCODE -ne 0 -or -not $prUrl) { Stop-Workflow "GitHub CLI could not create the PR." }

Write-Host "`nPR created: $prUrl" -ForegroundColor Green
Write-Host "Workflow is paused at the code review gate."
$codeApproval = Read-Host "Review the PR. Type APPROVE CODE to acknowledge your approval, or press Ctrl+C to leave this gate pending"
if ($codeApproval -cne "APPROVE CODE") { Stop-Workflow "Code approval was not given; no follow-up action was taken." }
Write-Host "Code approval recorded. No merge or other follow-up action was performed."
