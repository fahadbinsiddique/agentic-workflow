# Sessions

Session handoffs make the next agent productive without relying on conversation history.

## Current State

- `.agent/sessions/HANDOFF.md` — the current session state.
- `.agent/sessions/archive/` — archived handoffs.

## Starting a New Session

```bash
bash scripts/new-session.sh "TASK-ID short description"
```

The script archives the existing handoff (unless it is still the blank template) and creates a new one from `.agent/templates/session.md`.

## Required Content

- Objective.
- Completed work.
- Pending work.
- Important decisions.
- Verification evidence.
- Risks and blockers.
- Files changed.
- Next recommended task.
- Notes for the next session.

## Rules

- Write facts and actual results, not intentions.
- Include commands and outcomes.
- Do not include secrets, tokens, credentials, or personal data.
- The next agent must be able to continue from the handoff alone.
- Update the handoff before ending the session.
