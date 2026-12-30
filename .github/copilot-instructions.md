# Repository tooling

- Prefer `uv` for Python dependency management, virtual environments, script execution, and tool installation.
- Use commands such as `uv run`, `uv sync`, `uv add`, and `uv tool run` instead of direct `pip`, `python -m venv`, or globally installed Python package commands.
- Create or update `pyproject.toml` and `uv.lock` when a Python project or dependency change is required.

