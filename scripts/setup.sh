#!/bin/bash
# PR Feedback Skill - Setup Check
# Run this to verify prerequisites before using the skill

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m' # No Color

echo "Checking PR Feedback skill prerequisites..."
echo

# Check gh CLI installed
if ! command -v gh &> /dev/null; then
    echo -e "${RED}✗ gh CLI not installed${NC}"
    echo "  Install: https://cli.github.com/"
    echo "  macOS:   brew install gh"
    echo "  Linux:   sudo apt install gh  (or see docs)"
    exit 1
fi
echo -e "${GREEN}✓ gh CLI installed${NC} ($(gh --version | head -1))"

# Check gh authenticated
if ! gh auth status &> /dev/null; then
    echo -e "${RED}✗ gh CLI not authenticated${NC}"
    echo "  Run: gh auth login"
    exit 1
fi
echo -e "${GREEN}✓ gh CLI authenticated${NC}"

# Check we're in a git repo
if ! git rev-parse --git-dir &> /dev/null; then
    echo -e "${RED}✗ Not in a git repository${NC}"
    echo "  Navigate to your repo directory first"
    exit 1
fi
echo -e "${GREEN}✓ In git repository${NC}"

# Check if there's a PR for current branch
BRANCH=$(git branch --show-current)
if gh pr view "$BRANCH" --json number &> /dev/null; then
    PR_INFO=$(gh pr view "$BRANCH" --json number,baseRepository,headRepository,url \
        --jq '"\(.number)|\(.baseRepository.owner.login)/\(.baseRepository.name)|\(.url)"')
    PR_NUM=$(echo "$PR_INFO" | cut -d'|' -f1)
    REPO=$(echo "$PR_INFO" | cut -d'|' -f2)
    URL=$(echo "$PR_INFO" | cut -d'|' -f3)
    echo -e "${GREEN}✓ PR #${PR_NUM} found${NC} on ${REPO}"
    echo "  ${URL}"
else
    echo -e "⚠ No PR found for branch '${BRANCH}'"
    echo "  You can still use this skill by specifying a PR number"
fi

echo
echo -e "${GREEN}Setup complete. Ready to use handling-pr-feedback skill.${NC}"
