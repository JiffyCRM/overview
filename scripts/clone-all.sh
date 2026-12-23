#!/usr/bin/env bash
#
# Clone (or update) every JiffyCRM repository into a single folder.
#
# Usage:
#   ./scripts/clone-all.sh                 # creates ./JiffyCRM
#   ./scripts/clone-all.sh /path/to/JiffyCRM  # custom location
#
set -euo pipefail

# ---------- colors ----------
if [ -t 1 ]; then
    RED=$'\033[0;31m'
    GREEN=$'\033[0;32m'
    YELLOW=$'\033[1;33m'
    BLUE=$'\033[0;34m'
    CYAN=$'\033[0;36m'
    BOLD=$'\033[1m'
    NC=$'\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; NC=''
fi

# ---------- repo list (name|clone-url) ----------
# Add new services here as they are created.
REPOS=(
    "overview|https://github.com/JiffyCRM/overview.git"
    "ui|https://github.com/JiffyCRM/ui.git"
    "identity-link|https://github.com/JiffyCRM/identity-link.git"
    "membership|https://github.com/JiffyCRM/membership.git"
    "user|https://github.com/JiffyCRM/user.git"
    "entity|https://github.com/JiffyCRM/entity.git"
    "record|https://github.com/JiffyCRM/record.git"
    "agent|https://github.com/JiffyCRM/agent.git"
    "log|https://github.com/JiffyCRM/log.git"
    "email|https://github.com/JiffyCRM/email.git"
    "invitation|https://github.com/JiffyCRM/invitation.git"
    "wiki|https://github.com/JiffyCRM/wiki.git"
    "mcp-proto|https://github.com/JiffyCRM/mcp-proto.git"
)

# ---------- target folder ----------
if [ -n "${1:-}" ]; then
    TARGET="$1"
elif [ "$(basename "$(pwd)")" = "overview" ]; then
    TARGET=".."
else
    TARGET="./JiffyCRM"
fi
# Normalize Windows-style backslashes
TARGET="${TARGET//\\//}"
if [ ! -d "$TARGET" ]; then
    mkdir -p "$TARGET"
    printf '%bCreated target folder: %s%b\n' "$GREEN" "$TARGET" "$NC"
fi

# Resolve to an absolute path without relying on realpath (not available everywhere).
cd "$TARGET"
TARGET_ABS="$(pwd)"
printf '%bWorking in: %s%b\n\n' "$CYAN" "$TARGET_ABS" "$NC"

# ---------- helpers ----------

# Ensure a git repo has the remote 'origin' pointing at $2 and that the
# current branch tracks origin/main. This covers checkouts that were
# created with `git init` instead of `git clone` (no upstream tracking).
setup_remote_tracking() {
    local dir="$1"
    local url="$2"

    git -C "$dir" remote get-url origin >/dev/null 2>&1 || {
        printf '  %bAdding origin remote (%s)...%b\n' "$BLUE" "$url" "$NC"
        git -C "$dir" remote add origin "$url"
    }

    git -C "$dir" fetch origin >/dev/null 2>&1 || {
        printf '  %bWarning: could not fetch from origin%b\n' "$YELLOW" "$NC"
        return 1
    }

    local current_branch
    current_branch="$(git -C "$dir" rev-parse --abbrev-ref HEAD)"

    # Set upstream if the current branch doesn't track one.
    if ! git -C "$dir" rev-parse --verify --quiet "refs/remotes/origin/${current_branch}" >/dev/null 2>&1; then
        printf '  %bNo remote branch origin/%s found; checking default branch...%b\n' "$BLUE" "$current_branch" "$NC"
        # Try to detect the default branch from origin's HEAD.
        local default_branch
        default_branch="$(git -C "$dir" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@' || true)"
        if [ -n "$default_branch" ]; then
            git -C "$dir" checkout "$default_branch" >/dev/null 2>&1 || true
            current_branch="$default_branch"
        fi
    fi

    git -C "$dir" branch --set-upstream-to="origin/${current_branch}" "$current_branch" >/dev/null 2>&1 || true
}

# ---------- main ----------
cloned=0
pulled=0
skipped=0
fixed=0
failed=0

for entry in "${REPOS[@]}"; do
    name="${entry%%|*}"
    url="${entry#*|}"

    printf '%b===> %s%b\n' "$BOLD" "$name" "$NC"

    if [ -d "$name/.git" ]; then
        if ! git -C "$name" rev-parse --verify HEAD >/dev/null 2>&1; then
            skipped=$((skipped + 1))
            printf '  %bEmpty repository - skipping pull.%b\n' "$YELLOW" "$NC"
            continue
        fi

        printf '  %bPulling latest changes...%b\n' "$BLUE" "$NC"

        # If pull fails (e.g. no upstream tracking on a git-init checkout),
        # set up origin tracking and retry.
        if git -C "$name" pull --ff-only; then
            pulled=$((pulled + 1))
            printf '  %bUpdated.%b\n' "$GREEN" "$NC"
        else
            printf '  %bPull failed; configuring origin tracking...%b\n' "$YELLOW" "$NC"
            if setup_remote_tracking "$name" "$url"; then
                if git -C "$name" pull --ff-only; then
                    pulled=$((pulled + 1))
                    fixed=$((fixed + 1))
                    printf '  %bFixed tracking and updated.%b\n' "$GREEN" "$NC"
                else
                    failed=$((failed + 1))
                    printf '  %bStill failing after tracking fix.%b\n' "$RED" "$NC"
                fi
            else
                failed=$((failed + 1))
                printf '  %bCould not configure tracking.%b\n' "$RED" "$NC"
            fi
        fi
    elif [ -d "$name" ]; then
        skipped=$((skipped + 1))
        printf '  %bFolder exists but is not a git repo - skipping.%b\n' "$YELLOW" "$NC"
    else
        printf '  %bCloning %s...%b\n' "$BLUE" "$url" "$NC"
        if git clone "$url" "$name"; then
            cloned=$((cloned + 1))
            printf '  %bCloned.%b\n' "$GREEN" "$NC"
        else
            failed=$((failed + 1))
            printf '  %bClone failed.%b\n' "$RED" "$NC"
        fi
    fi
    echo
done

printf '%bSummary:%b cloned=%d pulled=%d fixed=%d skipped=%d failed=%d\n' \
    "$BOLD" "$NC" "$cloned" "$pulled" "$fixed" "$skipped" "$failed"

if [ "$failed" -gt 0 ]; then
    exit 1
fi
