---
id: commands-agent
title: Agent
---

This command downloads and synchronizes the official FSDA architecture and CLI documentation bundles into your workspace so IDE AI agents (Cursor, Windsurf, GitHub Copilot, Claude Code, etc.) can follow FSDA rules accurately.

## Workspace Guard

Must be executed inside an FSDA workspace root directory where `.fsda/config.yaml` is present. If executed outside, the command will abort immediately with an error.

## agent

```bash
fsda agent
```

Fetches the latest architecture and CLI reference bundles from GitHub Releases and installs them into the workspace root.

### What Happens

1. **Validates Arguments**: Ensures no extra positional arguments are supplied (`fsda agent` takes no additional arguments).
2. **Downloads Documentation Bundles**:
   - **Architecture Bundle (`fsda-agent-bundle.zip`)**: Fetches `AGENTS.md` and the official FSDA architectural specifications (`.fsda/architecture/`).
   - **CLI Reference Bundle (`fsda-cli-doc-bundle.zip`)**: Fetches the live CLI command and YAML plan documentation (`.fsda/cli/`).
3. **Refreshes Local Directories**: Removes existing `.fsda/architecture/` and `.fsda/cli/` folders if present, then extracts the updated files cleanly into the workspace root.
4. **Updates Root `.gitignore`**: Safely appends `.fsda/architecture/` and `.fsda/cli/` to the workspace root `.gitignore` (creating the file if missing) so downloaded reference files do not clutter repository commits.
5. **Operation Report**: Displays a structured terminal summary detailing all created, skipped, and injected files.

### Generated Workspace Structure

```text
your_workspace/
├── AGENTS.md                  # Universal AI agent entry point
├── .gitignore                 # Updated with .fsda/architecture/ and .fsda/cli/
└── .fsda/
    ├── architecture/          # Layer boundaries, naming conventions, and sequence guides
    └── cli/                   # CLI command flags, options, and YAML plan schemas
```

### Rerun Behavior

- **Safe & Idempotent**: Running `fsda agent` again refreshes `.fsda/architecture/` and `.fsda/cli/` with the latest official documentation without duplicating `.gitignore` entries.
- **Network Requirement**: Requires an active internet connection to download the release archives from GitHub; if the download fails, the command halts and reports an error.
