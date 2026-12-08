# Project Structure

```text
agentic-engineering-framework/
├── .github/
│   └── workflows/                 # CI/CD automation
│       └── publish.yml            # Automated npm publishing
├── bin/
│   └── agentic-init               # Main CLI entry point
├── config/                        # Configuration files
│   ├── detection.json             # Stack detection rules
│   ├── integrations.json          # Integration registry
│   └── manifest.json              # Source manifest
├── docs/                          # User documentation
│   ├── INSTALL.md                 # Installation guide
│   ├── CLI.md                     # CLI reference
│   ├── PROFILES.md                # Profile documentation
│   └── ARCHITECTURE.md            # Architecture overview
├── framework/                     # Universal core framework
│   ├── agents/                    # AI agent definitions
│   ├── core/                      # Core templates and configs
│   │   └── AGENTS.md              # Canonical agent config
│   ├── docs/                      # Framework documentation
│   ├── hooks/                     # Git hooks
│   ├── scripts/                   # Utility scripts
│   ├── skills/                    # Skill definitions
│   │   ├── backend-api/
│   │   ├── code-review/
│   │   ├── debugging/
│   │   └── ...                    # Other skills
│   └── templates/                 # Reusable templates
├── adapters/                      # Tool-specific adapters
│   ├── claude-code/               # Claude Code adapter
│   ├── kilo-code/                 # Kilo Code adapter
│   └── opencode/                  # OpenCode adapter
├── profiles/                      # Install profiles
│   ├── minimal.json               # Minimal profile
│   ├── core.json                  # Core profile (default)
│   ├── full.json                  # Full profile
│   └── enterprise.json            # Enterprise profile
├── lib/                           # Installer libraries
│   ├── installer.sh               # Core installer logic
│   ├── backup.sh                  # Backup/rollback
│   ├── hooks.sh                   # Git hook management
│   └── ...                        # Other libraries
├── package.json                   # npm package configuration
├── README.md                      # Project overview
├── LICENSE                        # MIT license
└── VERSION                        # Version number
```
