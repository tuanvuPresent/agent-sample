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
./scripts/Invoke-AgentTask.ps1 -Task "Describe the requested change"
```

The script first asks the BA agent to prepare a plan, prints it, and waits for the exact response `APPROVE PLAN`. It then calls Test Engineer and checks that a new test file exists and pytest can collect tests before it calls Python Developer. After development it runs the test suite, calls Code Reviewer, and creates a PR. It stops after printing the PR URL so a person can review the code.

This workflow runs through **Codex CLI** (`codex exec`) from PowerShell. It is not a desktop-only script. The repository-scoped agent definitions live in `.codex/agents/`.

The workflow expects a configured Git remote, a clean working tree, a non-default branch base, and `gh auth status` to succeed. It does not merge the PR.
