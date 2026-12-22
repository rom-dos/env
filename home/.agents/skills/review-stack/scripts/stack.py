#!/usr/bin/env python3
"""Find the open GitHub PR stack around a branch and plan one review worktree per PR.

Usage: stack.py [BRANCH] [--repo-dir DIR]

BRANCH defaults to the branch checked out in DIR (default: cwd). The stack is
followed through open PRs: down while a PR's base branch is itself the head of
an open PR, and up through every open PR based on a branch in the stack.

Prints JSON:
  {"repo": "/abs/repo/root", "current": "branch",
   "stack": [{"position", "number", "title", "url", "draft", "head", "base",
              "ticket", "review_branch"}],   # bottom (closest to trunk) first
   "warnings": [...]}

review_branch is "<TICKET>-pr-review"; the ticket ID comes from the PR title,
else the head branch, else "pr-<number>". A repeated name gets "-<position>".
Exits non-zero with a message on stderr when there is no open PR for BRANCH.
"""

import argparse
import json
import re
import subprocess
import sys


def run(argv, cwd):
    r = subprocess.run(argv, cwd=cwd, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"{' '.join(argv)} failed:\n{r.stderr.strip()}")
    return r.stdout.strip()


def ticket_id(pr):
    for text, pattern, flags in (
        (pr["title"], r"\b([A-Z][A-Z0-9]+-\d+)\b", 0),
        (pr["headRefName"], r"(?:^|[/_-])([A-Z][A-Z0-9]+-\d+)", 0),
        (pr["headRefName"], r"(?:^|/)([a-z][a-z0-9]+-\d+)(?=$|[/_-])", re.I),
    ):
        m = re.search(pattern, text, flags)
        if m:
            return m.group(1).upper()
    return f"pr-{pr['number']}"


def main():
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    ap.add_argument("branch", nargs="?")
    ap.add_argument("--repo-dir", default=".")
    args = ap.parse_args()

    root = run(["git", "rev-parse", "--show-toplevel"], args.repo_dir)
    current = args.branch or run(["git", "branch", "--show-current"], root)
    if not current:
        sys.exit("HEAD is detached; pass the stack's branch name explicitly.")

    prs = json.loads(
        run(
            [
                "gh",
                "pr",
                "list",
                "--state",
                "open",
                "--limit",
                "500",
                "--json",
                "number,title,url,isDraft,headRefName,baseRefName",
            ],
            root,
        )
    )
    by_head = {p["headRefName"]: p for p in prs}
    if current not in by_head:
        sys.exit(f"No open PR has head branch '{current}'.")

    warnings = []
    # Down to the bottom of the stack.
    chain = [by_head[current]]
    while (
        chain[0]["baseRefName"] in by_head
        and by_head[chain[0]["baseRefName"]] not in chain
    ):
        chain.insert(0, by_head[chain[0]["baseRefName"]])
    if chain[0]["headRefName"] != current:
        warnings.append(
            f"'{current}' is not the bottom of the stack; including the PRs below it."
        )

    # Up through every PR based on a branch already in the stack (breadth first).
    i = 0
    while i < len(chain):
        children = [
            p
            for p in prs
            if p["baseRefName"] == chain[i]["headRefName"] and p not in chain
        ]
        if len(children) > 1:
            names = ", ".join(f"#{c['number']}" for c in children)
            warnings.append(
                f"The stack branches at '{chain[i]['headRefName']}' ({names}); all are included."
            )
        chain.extend(children)
        i += 1

    stack, seen = [], set()
    for pos, p in enumerate(chain, 1):
        ticket = ticket_id(p)
        name = f"{ticket}-pr-review"
        if name in seen:
            name = f"{name}-{pos}"
        seen.add(name)
        stack.append(
            {
                "position": pos,
                "number": p["number"],
                "title": p["title"],
                "url": p["url"],
                "draft": p["isDraft"],
                "head": p["headRefName"],
                "base": p["baseRefName"],
                "ticket": ticket,
                "review_branch": name,
            }
        )

    json.dump(
        {"repo": root, "current": current, "stack": stack, "warnings": warnings},
        sys.stdout,
        indent=2,
    )
    print()


if __name__ == "__main__":
    main()
