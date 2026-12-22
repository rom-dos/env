---
name: review-stack
description: Review a stack of GitHub pull requests in parallel inside the Rex multiplexer. For every PR in the stack (including the checked-out one) it creates a worktrunk worktree named TICKET-pr-review, opens it as a new Rex tab with install/build, shell and Claude panes, starts /code-review of that PR against its own base branch, and collects each reviewer's findings back in this session. Use whenever the user asks to review a PR stack, stacked PRs, a gh stack, "every PR in the stack", or runs /code-review and mentions the stack or "each branch", while in a Rex terminal (REX_SESSION is set). Not for a single PR with no stack; run /code-review directly for that.
---

# Review a PR stack

This session only orchestrates the review and does not review any code itself.
Each PR gets its own worktree, Rex tab and Claude reviewer, so the reviews run
in parallel and each one sees only its PR's diff against that PR's base branch.
The reviewers send their findings back to this session, which combines them.

## 1. Check the preconditions

- `REX_SESSION` is set. If it isn't, stop and say this workflow needs a Rex terminal.
- The working directory is inside the repository the stack belongs to, and `gh` is authenticated.
- `~/.config/rex/pr_review.lua` exists. It creates each worktree and tab, and its header documents its arguments.

## 2. Work out the review options from the request

Pull these out of the user's request. Each reviewer receives the same options.

- **Level** (`low`, `medium`, `high` or `xhigh`). Pass `max` or `ultra` only when the user typed it, because those launch many agents each, multiplied by every PR in the stack. If no level is given, pass none and `/code-review` reuses the level used last.
- **Flags** such as `--comment`, `--fix` or `--max-findings N`. Forward only the ones the user asked for. `--comment` posts to GitHub and `--fix` edits the review worktree, so they are never defaults.

## 3. Find the stack

```bash
python3 ~/.agents/skills/review-stack/scripts/stack.py --repo-dir "$PWD"
```

The output lists the open PRs from the bottom of the stack to the top. Each entry has `number`, `head`, `base`, `title` and the `review_branch` to create. Show the user the planned PR → review branch list in a few lines, together with any `warnings`, then continue. The user has already asked for the review, so there's no need to wait for a go-ahead. Stop if the script exits with an error, for example when there is no open PR for the branch.

## 4. Learn this session's name

Call `ListAgents`. Its first line says "This session is NAME [ref]". Reviewers address their reports to NAME. Use `NAME [ref]` if the listing shows another session with the same name.

## 5. Open one review tab per PR

Run `pr_review.lua` once for each PR, in stack order and one at a time. Running them one at a time keeps the tabs in stack order and keeps git operations on the shared repository from overlapping.

```bash
args=$(jq -nc \
  --arg repo "$PWD" --arg sid "$REX_SESSION" \
  --argjson pr 123 --arg head "feature/SOFT-1-foo" --arg branch "SOFT-1-pr-review" \
  --arg label "SOFT-1 #123" --arg prompt "$prompt" \
  '{repo:$repo, session_id:$sid, pr:$pr, head:$head, branch:$branch, label:$label, prompt:$prompt}')
rex do ~/.config/rex/pr_review.lua --args "$args"
```

Set the label to `TICKET #NUMBER`. The prompt must be **one line**, because the script types it into the agent pane's shell after `cl`. Use this template:

```
You are one of several reviewers of a stacked PR series. Review only PR #NUMBER (HEAD -> BASE, "TITLE"), against its own base branch BASE and not the trunk. Run the code-review skill with arguments: LEVEL NUMBER FLAGS. When it finishes, use the SendMessage tool to send the complete findings (or "no findings") to the Claude session named ORCHESTRATOR, starting the message with "PR #NUMBER review:". Don't fix, commit or push anything unless the review flags ask for it.
```

Leave LEVEL and FLAGS out when they're empty. The script prints JSON. Keep `path`, `window_id`, `block_ids.agent`, `action` and `synced` for each PR.

**When the script fails:**

- If `wt` asks to approve the project's hooks, ask the user whether to approve them. With their yes, rerun that PR with `"yes": true` added to the arguments. Don't add it on your own, because it approves commands the repository will run.
- For any other error, report it and continue with the remaining PRs. Failing to open one tab shouldn't block the others.

**When the review branch already exists** (`action: reused`), the worktree from an earlier review was reused and fast-forwarded to the PR's current head. If `synced` is false, that worktree has local changes or commits and is not at the PR's head. Tell the user, because that reviewer will see stale code.

## 6. Hand over and wait

Tell the user which tabs are open: PR, tab label and worktree path. Mention that permission or folder-trust prompts in a tab need their attention there. Then end your turn. Each reviewer's report arrives in this session as a message.

When a report arrives, acknowledge it in one line (for example "#123 in, 2 findings, waiting on #124 and #125"). If a reviewer is silent for much longer than its siblings, look at its pane before assuming anything:

```bash
rex capture -s "$REX_SESSION" -b AGENT_BLOCK --trim | tail -40
```

A reviewer may be waiting at a permission prompt, may still be running, or may have finished without reporting. In the last case, ask it with SendMessage to send its findings.

## 7. Combine the reviews

Once every PR has reported, write one summary with a section per PR in stack order, bottom first:

- **PR #N, title (head → base):** its findings, most severe first, each with `file:line` and the failure scenario. Keep the reviewer's wording rather than re-deriving the findings.
- **Across the stack:** what only the full stack shows. For example, an issue in a lower PR that an upper PR fixes (worth moving down), the same problem repeated in several PRs, or changes that landed in the wrong PR.

End by offering the cleanup but don't do it unprompted, because the user may want to keep working in the review tabs: close the tabs with `rex window close -s "$REX_SESSION" WINDOW_ID...` and remove the worktrees with `wt remove REVIEW_BRANCH`. The review branches exist only locally and are never pushed.

## Gotchas

- **The orchestrator's own branch can't be checked out a second time.** Git refuses to check out a branch in two worktrees. That's why every PR, including the current one, gets a separate `TICKET-pr-review` branch created from `origin/HEAD_BRANCH`.
- **No dev server.** The top-left pane runs only install and build, because several review tabs running `dev` at once would fight over the same port. If the user wants one running, they start it in that tab.
- **Base comes from origin.** The script fetches the PR's head and branches from `origin/HEAD_BRANCH`, so unpushed local commits on the checked-out branch aren't reviewed. That matches what the PR shows on GitHub.
- **The new tab doesn't take focus.** The script switches back to the tab that was active before it ran, so the user stays in this one. Pass `"focus": true` to change that.
