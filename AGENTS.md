# Repository guidance

## Project

- This is a Python 3.11+ FastAPI sample. Keep the application small and typed.
- Run checks with `pytest -q`; install development dependencies with `python -m pip install -e ".[dev]"`.
- Keep endpoint behavior covered by tests in `tests/`.

## Agent workflow

- For tasks run through `scripts/Invoke-AgentTask.ps1`, follow the order enforced by that script: BA plan → explicit human plan approval → Test Engineer → script test-file and collection checks → Python Developer → script full test run → Code Reviewer → PR creation → human code review.
- Do not treat this file or an agent prompt as an execution gate. The PowerShell script owns the state transitions and must stop when a gate fails.
- Each phase agent works only on its assigned responsibility and returns a concise result with changed paths and any blockers.
- Never merge a PR as part of this workflow.
