---
name: handling-pr-feedback
description: Addresses GitHub PR code review comments systematically. Fetches all comments (human + bot, resolved + unresolved), parses CodeRabbit review bodies, categorizes by priority, and tracks progress. Use when asked to address PR feedback, fix review comments, or respond to code review.
---

# PR Feedback Skill

Systematically address GitHub PR code review comments. Validates each comment by reading code, presents findings with proposed fixes, waits for confirmation, then fixes one commit per comment with replies to the exact threads.

## Golden Rules

> **NEVER trust comments blindly.** Read the code. Verify the issue exists. Run experiments if unsure.
>
> **NEVER fix without confirmation.** Present your findings first. Wait for the user to approve.
>
> **ONE commit per comment.** Fix → commit → push → reply to thread. Then next comment.
>
> **ALWAYS reply to the exact thread.** Not the general PR conversation. Include the commit hash.

## Prerequisites

Before starting, verify `gh` CLI is installed and authenticated:

```bash
# Quick check (must pass both)
gh auth status
gh pr view --json number
```

If either fails, run the setup script: `bash ~/.config/agents/skills/handling-pr-feedback/scripts/setup.sh`

## Workflow

### 1. Detect PR Context

**Run this first.** Extract owner, repo, and PR number from the current branch. Use `baseRepository` for API calls (works correctly with forks):

```bash
gh pr view --json number,baseRepository,headRepository,url \
  --jq '{
    pr: .number,
    owner: .baseRepository.owner.login,
    repo: .baseRepository.name,
    head_owner: .headRepository.owner.login,
    head_repo: .headRepository.name,
    url: .url
  }'
```

Store these values. All subsequent commands use `owner` and `repo` from `baseRepository` (the upstream repo where the PR lives, not the fork).

If the user provides a specific PR number instead:
```bash
gh pr view {user_provided_pr} --json number,baseRepository,url \
  --jq '{pr: .number, owner: .baseRepository.owner.login, repo: .baseRepository.name, url: .url}'
```

### 2. Fetch All Comments

PR comments live in **multiple places** — fetch ALL of these:

```bash
# REST API: Individual file comments (line-level review comments)
gh api repos/{owner}/{repo}/pulls/{pr}/comments --paginate

# REST API: Review submissions (contains CodeRabbit/bot review bodies)
gh api repos/{owner}/{repo}/pulls/{pr}/reviews --paginate

# GraphQL: Most reliable for thread resolution status
gh api graphql -f query='
query($owner: String!, $repo: String!, $pr: Int!) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $pr) {
      reviewThreads(first: 100) {
        nodes {
          id
          isResolved
          comments(first: 10) {
            nodes {
              id
              author { login }
              body
              path
              line
            }
          }
        }
      }
    }
  }
}' -f owner="{owner}" -f repo="{repo}" -F pr={pr}
```

### 3. Parse CodeRabbit Reviews

CodeRabbit reviews have structured markdown in the review body. Look for these sections:

- `## Actionable comments posted: N` — required changes
- `## Nitpick comments:` — optional style suggestions  
- `## Outside diff range comments:` — context from unchanged code
- `## Summary by CodeRabbit` — overview (informational only)

Extract each section and treat as individual items with priority based on section type.

### 4. Categorize by Priority

Process comments in this order:

1. **BUG** — Functional bugs, incorrect logic (fix immediately)
2. **Actionable** — Required changes from reviewers
3. **Human unresolved** — Unresolved threads from human reviewers
4. **Nitpick** — Style/preference suggestions (address if easy)
5. **Optional** — FYI comments, praise, questions

### 5. Validate Every Comment

**ASSUME ALL COMMENTS ARE WRONG UNTIL PROVEN OTHERWISE.**

Review comments — especially from bots like CodeRabbit — are frequently incorrect, outdated, or misunderstand the code context. You MUST independently verify each comment before presenting it to the user.

**For EVERY comment, do ALL of the following:**

1. **Read the actual code** at the referenced file and line — do not rely on the comment's description
2. **Understand the surrounding context** — read the function, check imports, understand the data flow
3. **Verify the issue actually exists** — does the code have the problem described? Or did the bot misunderstand?
4. **Check if already fixed** — look at recent commits; the comment may reference outdated code
5. **Evaluate the suggested fix** — would it actually solve the problem? Would it break something else?
6. **Run experiments if uncertain** — write a quick test, run the code, check behavior. Do not guess.

**Form your own independent assessment for each comment:**
- ✅ **Valid issue** — you verified the code has the problem described
- ❌ **Not an issue** — you verified the code is correct; reviewer/bot misunderstood
- ⚠️ **Unclear** — you could not determine validity; need user input
- 🔄 **Already addressed** — you verified it was fixed in a subsequent commit

**Examples of common false positives from bots:**
- "This function doesn't handle errors" — but it does, via a defer or wrapper
- "Missing nil check" — but nil is impossible due to earlier validation
- "Unused variable" — but it's used in a conditional compilation or generated code
- "Race condition" — but access is serialized by design

**If you cannot confidently validate a comment, say so.** Do not blindly accept or reject it.

### 6. Present Findings and Wait for Confirmation

**STOP. DO NOT FIX ANYTHING YET.**

After validating all comments, you MUST present your research findings to the user and wait for explicit confirmation before making any changes. Never skip this step unless the user has explicitly said "fix everything without asking" or similar.

**Your presentation MUST include for EVERY comment:**

1. **The comment** — who said it, what file/line, what they're asking for
2. **Your research** — what you found when you read the code and ran experiments
3. **Your verdict** — ✅ Valid, ❌ Not an issue, ⚠️ Unclear, or 🔄 Already fixed
4. **Your reasoning** — why you reached that verdict (cite specific code)
5. **Your proposed fix** — if valid, exactly what you plan to change

**Then ask: "Which of these should I address?"**

**Example presentation format:**
```
I analyzed 5 open comments on PR #123. Here are my findings:

---

**1. BUG: column_test.go:3178** (from @coderabbitai)
> "Sort benchmark uses wrong desc parameter value"

📖 **My research:** I read the Sort function signature at column.go:245. It takes
`Sort(indices []int, descending bool)`. The benchmark at line 3178 calls
`Sort(idx, false)` but labels it "descending".

✅ **Verdict: Valid issue**

💡 **Proposed fix:** Swap the boolean — use `Sort(idx, true)` for the descending
benchmark and `Sort(idx, false)` for ascending.

---

**2. Nitpick: index_test.go:635** (from @coderabbitai)
> "Add desc=true benchmark variant"

📖 **My research:** Current benchmarks only test ascending sort. Adding descending
would improve coverage. Low effort, ~5 lines.

✅ **Verdict: Valid, optional improvement**

💡 **Proposed fix:** Duplicate BenchmarkSort, add `desc: true` variant.

---

**3. Human: "Add unit tests for ColumnBuffer sorting"** (from @kamstrup)

📖 **My research:** sortWithSortable at buffer.go:89 has no direct test coverage.
I checked buffer_test.go — only tests sorting via the Column interface, not the
internal paths.

✅ **Verdict: Valid**

💡 **Proposed fix:** Add TestSortWithSortable covering edge cases (empty, single
element, already sorted, reverse sorted).

---

**4. Human: "Use radix select instead of sorting"** (from @tsenart)

📖 **My research:** I checked IntColumn.Select at int_column.go:156. It already
calls msdRadixSelectInt64Indices (line 162). This was implemented in commit ab3f2e1.

🔄 **Verdict: Already addressed**

💡 **Proposed action:** Reply to confirm this is done.

---

**5. Nitpick: utils.go:42** (from @coderabbitai)
> "Consider using constants instead of magic numbers"

📖 **My research:** The code uses `1024` as a buffer size. I checked — this value
is only used once and is a standard power-of-2 buffer size. Adding a constant
would add indirection without benefit.

❌ **Verdict: Not an issue**

💬 **Reasoning:** This is a false positive. The "magic number" is a well-understood
default buffer size, not a domain-specific constant that needs naming.

---

**Summary:**
- ✅ Valid issues to fix: #1, #2, #3
- 🔄 Already done (just reply): #4
- ❌ Not an issue (skip): #5

**Which should I address?**
```

**Wait for the user to respond.** Do not proceed until they confirm.

### 7. Track Progress

After user confirms which items to address, create a todo list:

```
- [ ] BUG: Fix inverted parameter in Sort benchmark
- [ ] Nitpick: Add desc=true benchmark variant
- [ ] Human: Reply confirming radix select is implemented
```

Mark items completed as you go.

### 8. Address Confirmed Items

**CRITICAL RULES:**
1. **ONE COMMIT PER COMMENT.** Never batch multiple feedback items into a single commit. Each comment gets its own atomic commit.
2. **ALWAYS REPLY TO THE EXACT COMMENT THREAD.** After pushing, reply to the specific comment thread (not the general PR conversation) with the commit hash.

**For each approved item, follow this exact sequence:**

1. Read the referenced file/line
2. Make the fix
3. Verify with tests/build if applicable
4. **Commit immediately** — one focused commit for this one comment
5. **Push immediately** — commit must be visible before replying
6. **Reply to the specific comment thread** with the commit hash
7. Mark as done in todo list
8. **Then move to the next comment** — repeat steps 1-7

**Example: Complete cycle for ONE comment:**
```bash
# 1-3. Make the fix, verify it works

# 4. Commit (ONE comment = ONE commit)
git add path/to/file.go
git commit -m "fix(column): correct desc parameter in Sort benchmark

Addresses review feedback: benchmark label was inverted."

# 5. Push immediately
git push

# 6. Reply to the SPECIFIC comment thread with commit hash
gh api repos/{owner}/{repo}/pulls/{pr}/comments/{comment_id}/replies \
  -f body="Fixed in $(git rev-parse --short HEAD)"

# 7. Mark done, then start next comment
```

**Why one commit per comment?**
- Reviewers can see exactly which commit addressed their feedback
- Easy to revert a single fix if needed
- Clear audit trail linking comments to changes
- Avoids mega-commits that are hard to review

### 9. Reply to Comment Threads

**You MUST reply to the exact comment thread, not the general PR conversation.**

First, find the comment ID for the thread you're responding to:
```bash
gh api repos/{owner}/{repo}/pulls/{pr}/comments \
  --jq '.[] | {id, path, line, body: .body[:80]}'
```

Then reply to that specific thread:
```bash
# REST API (for review comments)
gh api repos/{owner}/{repo}/pulls/{pr}/comments/{comment_id}/replies \
  -f body="Fixed in $(git rev-parse --short HEAD)"
```

For GraphQL review threads (when you have the thread ID from step 2):
```bash
gh api graphql -f query='
mutation($threadId: ID!, $body: String!) {
  addPullRequestReviewThreadReply(input: {pullRequestReviewThreadId: $threadId, body: $body}) {
    comment { id }
  }
}' -f threadId="{thread_id}" -f body="Fixed in $(git rev-parse --short HEAD)"
```

**NEVER use `gh pr comment` for feedback responses** — that posts to the general conversation, not the specific thread.

## Quick Reference

```bash
# View PR in browser
gh pr view --web

# List all comments (simple view)
gh pr view --comments

# Get unresolved threads only
gh api graphql -f query='
query($owner: String!, $repo: String!, $pr: Int!) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $pr) {
      reviewThreads(first: 100) {
        nodes {
          isResolved
          comments(first: 1) { nodes { author { login } body path line } }
        }
      }
    }
  }
}' -f owner="{owner}" -f repo="{repo}" -F pr={pr} \
  --jq '.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved == false)'
```

## Common Patterns

### Bot Reviews (CodeRabbit, etc.)
- Found in `/reviews` API, not `/comments`
- Body contains full analysis with multiple items
- Parse markdown structure to extract individual points

### Human Comments
- May be in either API endpoint
- Check `isResolved` field in GraphQL for thread status
- Often have follow-up discussion in threads

### Line Comments  
- `path` and `line` fields indicate exact location
- `diff_hunk` shows the surrounding context
- May be marked "outdated" if the file changed

### Fork PRs
- Always use `baseRepository` (upstream) for API calls, not `headRepository` (fork)
- The PR lives on the base repo; comments are fetched from there
- Push goes to the head repo (your fork), but comment replies go to base repo

## Troubleshooting

### "gh: command not found"
Run the setup script: `bash ~/.config/agents/skills/handling-pr-feedback/scripts/setup.sh`

### "no pull requests found for branch"
Either:
- You're on a branch without a PR — create one first with `gh pr create`
- The PR is on a different branch — specify the PR number explicitly

### Comment reply fails with 404
- The comment ID may be wrong — re-fetch with the comments API
- For bot review comments, use the GraphQL mutation with the thread ID instead

### "Not found" when fetching from fork
- Make sure you're using `baseRepository` (the upstream), not `headRepository` (your fork)
- The PR and its comments live on the upstream repo
