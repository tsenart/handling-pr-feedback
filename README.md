# handling-pr-feedback

Systematically address GitHub PR code review comments and CI check failures. Validates each item by reading code and logs, presents findings with proposed fixes, waits for confirmation, then fixes one commit per item with replies to exact threads.

## Installation

### Amp

```bash
amp skill add --global tsenart/handling-pr-feedback --name handling-pr-feedback --overwrite
```

### Claude Code

```bash
git clone https://github.com/tsenart/handling-pr-feedback.git ~/.claude/skills/handling-pr-feedback
```

### Manual

Clone or copy to your skills directory and reference in your agent config.

## Prerequisites

Requires the GitHub CLI (`gh`) installed and authenticated:

```bash
# Check prerequisites
bash .agents/skills/handling-pr-feedback/scripts/setup.sh
```

Or manually:
```bash
gh auth status
gh pr view --json number
```

## What's Included

- **.agents/skills/handling-pr-feedback/SKILL.md** — Main skill instructions
- **.agents/skills/handling-pr-feedback/scripts/setup.sh** — Prerequisite checker for gh CLI

## Usage

The skill activates automatically when you ask to:
- Address PR feedback
- Fix review comments
- Handle failing CI checks
- Respond to code review
- Handle bot suggestions

## Golden Rules

The skill enforces these behaviors:

1. **NEVER trust feedback blindly** — Read the code/logs. Verify the issue exists. Run experiments if unsure.
2. **NEVER fix without confirmation** — Present findings first. Wait for approval.
3. **ONE commit per item** — Fix → commit → push → reply to thread. Then next item.
4. **ALWAYS reply to the exact thread** — Not the general PR conversation. Include the commit hash.
5. **ALWAYS check CI status** — Failed checks are as important as review comments. Handle them first.

## Workflow

1. **Detect PR context** — Extract owner/repo/PR from current branch (works with forks)
2. **Check CI status** — Identify failed checks (lint, build, test)
3. **Fetch CI logs** — Get failure details from GitHub Actions
4. **Fetch all comments** — REST API + GraphQL to get everything (human + bot, resolved + unresolved)
5. **Parse bot reviews** — Extract individual items from structured markdown
6. **Categorize by priority** — CI Failure → BUG → Actionable → Human → Nitpick → Optional
7. **Validate every item** — Read code/logs, verify issue exists, run experiments if needed
8. **Present findings** — Show research, verdict, proposed fix for each. Wait for confirmation.
9. **Fix one at a time** — One commit per item, push, reply to exact thread with commit hash

## Example Session

```
User: Address the PR feedback

Agent: I analyzed 3 open comments on PR #42. Here are my findings:

**1. BUG: handler.go:128** (from bot)
> "Error not handled"

📖 My research: I checked line 128. The error IS handled — it's returned on line 130.
❌ Verdict: Not an issue — bot misread the code.

**2. Human: "Add timeout to HTTP client"** (from @reviewer)

📖 My research: http.DefaultClient has no timeout. Production requests could hang forever.
✅ Verdict: Valid issue
💡 Proposed fix: Create custom client with 30s timeout.

**3. Nitpick: "Use constants for status codes"** (from bot)

📖 My research: Only used once. Adding constant would be over-engineering.
❌ Verdict: Not an issue

**Summary:**
- ✅ Fix: #2
- ❌ Skip: #1, #3

Which should I address?
```

## License

MIT
