# FastAPI Agent Workflow Starter

Small FastAPI service with a health endpoint, a pytest check, and a PowerShell workflow that enforces the Test → Dev sequence.

## Run locally

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
uvicorn app.main:app --reload
pytest -q
```

The health endpoint is `GET http://127.0.0.1:8000/health` and returns `{"status":"ok"}`.

## Run the gated agent workflow

From a clean Git branch with Codex CLI, Python, Git, and GitHub CLI (`gh`) installed and authenticated:

```powershell
./scripts/Invoke-AgentTask.ps1 -Task "Describe the requested change" -TrustProjectConfig
```

The `-TrustProjectConfig` switch explicitly opts into loading this checkout's `.codex/agents` configuration. The script asks the BA for a plan and waits for `APPROVE PLAN`, then requires phase completion markers and validates new tests before calling Python Developer. It runs the full suite, calls Code Reviewer, creates a PR, and waits for `APPROVE CODE`.

This workflow runs through **Codex CLI** (`codex exec`) from PowerShell. It is not a desktop-only script. The repository-scoped agent definitions live in `.codex/agents/`.

## Automatically handle PR review comments

The watcher listens for submitted reviews, then passes review comments through the BA → Test Engineer → test gate → Python Developer → full test suite → Code Reviewer sequence. If all gates pass, it commits and pushes to the same PR branch. Human code review is still required before merge. Review text is treated as untrusted input.

Start a hidden watcher for PR #1:

```powershell
./scripts/Start-PRReviewWatcher.ps1 -PullRequestNumber 1
```

The watcher installs as a Windows Scheduled Task for the current user, starts now and again at sign-in, and writes logs under `.codex/workflow/`. It requires this repository checkout to be trusted, `gh auth status` to succeed, and Codex CLI, Python, and Git to be available on PATH. It uses GitHub CLI's review event stream and reconnects if the stream ends.

Stop it with:

```powershell
./scripts/Stop-PRReviewWatcher.ps1 -PullRequestNumber 1
```

The workflow expects a configured Git remote, a clean working tree, a non-default branch base, and `gh auth status` to succeed. It does not merge the PR.
