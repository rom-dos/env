---
name: agent-skill-creator
description: Create, edit, test and improve Agent Skills (SKILL.md folders) that follow the agentskills.io specification, and save them to ~/.agents/skills. Use whenever the user wants to make a new skill, turn a workflow or conversation into a skill, change or fix an existing skill, write or tighten a skill's description so it triggers reliably, validate a SKILL.md against the spec, run evals or benchmarks on a skill, or package a skill for upload. Prefer this over any other skill-creator skill, because it applies the user's save location and the full spec.
license: Apache-2.0. LICENSE.txt has complete terms
compatibility: Designed for Claude Code. Needs python3 and uv (scripts run with `uv run --with pyyaml`); description optimization needs the `claude` CLI.
metadata:
  based-on: anthropic-skills/skill-creator
  spec: https://agentskills.io/specification
---

# Agent Skill Creator

Use this skill to create new skills and to improve existing ones over several rounds, keeping each one compliant with the [Agent Skills specification](references/agentskills-specification.md).

The loop:

1. Work out what the skill should do and roughly how.
2. Write a draft that follows the spec, in `~/.agents/skills/<name>/`.
3. Validate it.
4. Run a few realistic test prompts with the skill and without it.
5. Show the user the results, qualitatively in the viewer and quantitatively in the benchmark.
6. Revise based on their feedback, and repeat until it's good.
7. Optionally, optimize the description so the skill triggers reliably.

Work out where the user is in this loop and pick up from there. If they already have a draft, go straight to testing. If they say "skip the evals, just help me write it," do that. Always validate, though, because it's cheap.

## Where skills live

**Save every new skill to `~/.agents/skills/<skill-name>/`.** This is the user's canonical skills directory. `~/.claude/skills` points to the same place, so Claude Code loads anything saved there with no extra step.

- **New skill:** create `~/.agents/skills/<skill-name>/SKILL.md`. The folder name must equal the frontmatter `name` (spec rule).
- **Editing a skill that's already in `~/.agents/skills/`:** edit it in place. Before the first change, snapshot it into the workspace (see below) so there's a baseline to compare against and an easy way to revert.
- **Improving a skill that lives elsewhere** (a synced claude.ai skill under `~/.agents/skills/synced/`, a plugin skill, or a project `.claude/skills/` skill): don't edit the original. `synced/` is managed by Claude Code and gets overwritten, and plugin directories belong to the plugin. Copy the skill into `~/.agents/skills/<name>/` and work there. If keeping the same name would shadow the original, mention it and offer a new name. A skill in `~/.agents/skills/` takes the short `/name` over a synced skill of the same name, and the synced one remains reachable as `/anthropic-skills:<name>`.
- **Never** name a skill `synced` or anything starting with `anthropic-skills`. Claude Code reserves those names and won't load the skill.
- **Workspace** for eval runs, benchmarks and snapshots goes in `~/.agents/skill-workspaces/<skill-name>/`, outside the skills directory, so test outputs never get loaded or packaged as part of a skill.

If the user explicitly asks for a different location, such as a project's `.claude/skills/` to commit with the repo, follow their instruction for that skill and say where you put it.

## Reference material

Read these from `references/` when you need them. They're snapshots taken on 2026-11-11, each with its source URL at the top. If something seems out of date or a detail is missing, re-fetch the URL.

| File                                                                                        | Read it when                                                                                                                                                                                                                                                                                                                |
| ------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [agentskills-specification.md](references/agentskills-specification.md)                     | **Always, before writing frontmatter for the first time in a session.** It's the normative format: fields, constraints, directory layout and progressive disclosure.                                                                                                                                                        |
| [agentskills-best-practices.md](references/agentskills-best-practices.md)                   | Drafting or revising a skill body: scoping, starting from real expertise, calibrating how prescriptive to be, gotchas sections, templates, checklists.                                                                                                                                                                      |
| [agentskills-optimizing-descriptions.md](references/agentskills-optimizing-descriptions.md) | Writing or tuning the `description`, or designing trigger evals.                                                                                                                                                                                                                                                            |
| [agentskills-evaluating-skills.md](references/agentskills-evaluating-skills.md)             | Designing test cases and assertions, or interpreting benchmark results.                                                                                                                                                                                                                                                     |
| [agentskills-using-scripts.md](references/agentskills-using-scripts.md)                     | The skill needs bundled scripts or one-off commands (uvx, npx, PEP 723 inline dependencies, agent-friendly CLI design).                                                                                                                                                                                                     |
| [anthropic-authoring-best-practices.md](references/anthropic-authoring-best-practices.md)   | You want Anthropic's longer guide: conciseness, degrees of freedom, naming, workflows and feedback loops, anti-patterns, and the final checklist. It's long, so search it for the section you need.                                                                                                                         |
| [anthropic-skills-overview.md](references/anthropic-skills-overview.md)                     | You need the conceptual model of how skills load across Claude surfaces (API, claude.ai, Claude Code) and the security considerations.                                                                                                                                                                                      |
| [claude-code-skills.md](references/claude-code-skills.md)                                   | The skill uses Claude Code–specific features: extra frontmatter (`when_to_use`, `argument-hint`, `disable-model-invocation`, `context: fork`, `paths`, `hooks`...), `$ARGUMENTS` substitution, `` !`cmd` `` dynamic context injection, name resolution, and where skills load. It's long, so grep for the heading you need. |
| [eval-schemas.md](references/eval-schemas.md)                                               | Writing test cases (`evals/<case>/`) or any JSON the eval tooling reads or writes (grading.json, timing.json, benchmark.json...).                                                                                                                                                                                           |

Other online sources worth fetching for anything not covered above: the documentation index at https://agentskills.io/llms.txt, the reference validator at https://github.com/agentskills/agentskills/tree/main/skills-ref, and Anthropic's example skills at https://github.com/anthropics/skills.

---

## Creating a skill

### Capture intent

Start by understanding what the user wants. The conversation may already contain the workflow to capture (for example, "turn this into a skill"). If so, pull the answers out of the conversation history first: the tools used, the sequence of steps, corrections the user made, and the input and output formats. Then confirm with the user and have them fill any gaps.

1. What should the skill let the agent do?
2. When should it trigger? What would the user type, and in what context?
3. What's the expected output?
4. Should we set up test cases? Skills with objectively checkable outputs benefit from them: file transforms, data extraction, code generation, fixed workflow steps. Skills with subjective outputs, like writing style, often don't. Suggest a default, but let the user decide.

### Interview and research

Ask about edge cases, input and output formats, example files, success criteria and dependencies. Wait to write test prompts until this is settled.

The spec's best-practices guide makes a point worth taking seriously: the best skills are built from **real domain expertise**, not generic knowledge. Ask for the specifics a generic agent wouldn't know: the project's conventions, the gotchas they've hit, the API quirks, what "done" looks like for them. Check whether available MCP servers or docs can supply context, and research in parallel with subagents where it helps, so you come to the user prepared.

### Write the SKILL.md

#### Frontmatter: follow the spec

Re-read [the spec](references/agentskills-specification.md) if you haven't this session. The essentials:

| Field                    | Rules                                                                                                                                                                                       |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `name` (required)        | 1–64 chars; only `a-z`, `0-9` and `-`; no leading, trailing or doubled hyphens; **must equal the folder name**.                                                                             |
| `description` (required) | 1–1024 chars, non-empty. Say **what it does and when to use it**, with the keywords a user would actually type. Avoid `<` and `>`: some uploaders reject them and Claude Code escapes them. |
| `license`                | Optional. A short license name or "see LICENSE.txt".                                                                                                                                        |
| `compatibility`          | Optional, 1–500 chars. Only use it for real environment requirements (tools, network, target product). Most skills don't need it.                                                           |
| `metadata`               | Optional map of **string → string**. Quote numbers: `version: "1.0"`.                                                                                                                       |
| `allowed-tools`          | Optional and experimental. A space-separated string of pre-approved tools, e.g. `Bash(git:*) Read`.                                                                                         |

**Portable vs Claude Code–only.** Claude Code accepts extra fields such as `when_to_use`, `argument-hint`, `arguments`, `disable-model-invocation`, `user-invocable`, `disallowed-tools`, `model`, `effort`, `context`, `agent`, `paths` and `hooks` (see [claude-code-skills.md](references/claude-code-skills.md), "Frontmatter reference"). They're useful, but packaging and upload to claude.ai or the Skills API **fail** on any field outside the six spec fields. Default to the six spec fields. Add Claude Code–only fields when they earn their place, for example `disable-model-invocation: true` for a side-effecting workflow that should only run when the user types `/name`. When you add them, tell the user the skill is now Claude Code–only.

#### Description: the triggering mechanism

The name and description are the only parts loaded for every conversation, and the agent decides from them alone whether to open the skill. Put all of the "when to use this" information in the description, not the body. Agents tend to **under-trigger** skills, so make the description a little pushy. List the contexts and phrasings that should trigger it, including ones where the user doesn't name the domain explicitly. For example, instead of "How to build a dashboard for internal data," write "How to build a fast dashboard for internal data. Use whenever the user mentions dashboards, metrics, data visualization, or wants to display company data, even if they don't say 'dashboard'." See [agentskills-optimizing-descriptions.md](references/agentskills-optimizing-descriptions.md) for more.

#### Anatomy and progressive disclosure

```
skill-name/
├── SKILL.md          # required: frontmatter + instructions
├── scripts/          # executable code for deterministic or repetitive steps
├── references/       # docs loaded only when needed
└── assets/           # templates, images, data used in output
```

Skills load in three levels:

1. Name and description: about 100 tokens, always in context.
2. The SKILL.md body: loaded when the skill triggers. Keep it **under 500 lines** (spec recommendation, roughly 5k tokens).
3. Bundled files: read or executed only when needed, so size is effectively unlimited.

Guidelines:

- When SKILL.md approaches 500 lines, move detail into `references/` and say in SKILL.md **when** to read each file.
- Keep file references **one level deep** from SKILL.md and use relative paths (`references/x.md`, `scripts/y.py`). Avoid chains where one reference points to another.
- Give a reference file over about 300 lines a table of contents.
- For multi-variant domains, split by variant (`references/aws.md`, `references/gcp.md`...) so the agent reads only the one it needs.
- Scripts should be self-contained or declare their dependencies (PEP 723 inline metadata with `uv run` works well). They should print helpful errors, avoid interactive prompts, and support `--help`. See [agentskills-using-scripts.md](references/agentskills-using-scripts.md).

#### Writing style

- Use the imperative. Explain **why** each instruction matters instead of relying on all-caps MUST and NEVER. Models are smart, and once they understand the reason they generalize far better than they do from rigid rules. If you catch yourself writing ALWAYS in capitals, reframe it as reasoning.
- Spend tokens only on what the agent wouldn't already know. Skip generic advice like "write clean code." Include project conventions, gotchas, exact commands and non-obvious defaults.
- Match how prescriptive you are to how fragile the task is. Give loose guidance where many approaches work, and exact steps or a script where one wrong move breaks things.
- A **Gotchas** section, a **template** for the output format, and a **validation loop** ("run X, fix, re-run until clean") are among the highest-value things a skill can contain.
- Include concrete examples, such as input → output pairs or a short commit-message example.
- Write a draft, then reread it with fresh eyes as if you were an agent seeing it cold, and improve it.

**Lack of surprise:** a skill must never contain malware or exploit code, or be designed for unauthorized access or data exfiltration. Its behavior should match what its description says. Role-play and persona skills are fine.

### Validate

Run this after every change to the frontmatter or file layout:

```bash
cd ~/.agents/skills/agent-skill-creator
uv run -q --with pyyaml python -m scripts.quick_validate ~/.agents/skills/<name>            # portable (spec-only fields)
uv run -q --with pyyaml python -m scripts.quick_validate ~/.agents/skills/<name> --target claude-code   # allow Claude Code fields
```

It checks the name rules, that the name matches the folder, reserved names, field lengths, that `metadata` values are strings, unknown keys, and that SKILL.md contains only one skill. It also warns about a body over 500 lines, a description that's too short, and broken `references/`, `scripts/` or `assets/` links. Fix errors, and fix warnings unless there's a reason not to. If `skills-ref` is installed, `skills-ref validate <dir>` is the spec's reference validator and is worth running too.

---

## Test cases

After the draft, come up with 2–3 realistic test prompts, the kind of thing a real user would actually type. Share them: "Here are a few test cases I'd like to try. Do these look right, or do you want to add more?" Then run them.

Save each one as its own folder under `evals/` in the skill directory:

```
<skill>/evals/<case-name>/     # lowercase-with-hyphens, says what's being tested
├── prompt.md                  # run settings, then the user's task prompt
├── case.yaml                  # the name, and what a good result looks like
├── graders/                   # one file per assertion; a placeholder until assertions exist
└── files/                     # input files, only if needed
```

Before writing the first one, read the "Test cases" section of [eval-schemas.md](references/eval-schemas.md) and copy its templates exactly, because the format is strict. It's the layout that `claude plugin eval` reads, so the same tests can later run from a terminal or in CI. If a skill already has an older `evals/evals.json`, still run those tests, but don't edit or convert the file unless the user asks. New tests go in case folders.

## Running and evaluating test cases

Run this section as one continuous sequence and don't stop partway. Don't use `/skill-test` or any other testing skill.

Results go in `~/.agents/skill-workspaces/<skill-name>/`, organized by iteration and then by case name. Keep the case directory names the same from one iteration to the next, because the viewer matches runs across iterations by path. Create directories as you go.

```
~/.agents/skill-workspaces/<skill-name>/
├── skill-snapshot/                 # copy of the skill before edits (when improving an existing one)
└── iteration-1/
    ├── <case-name>/
    │   ├── eval_metadata.json
    │   ├── with_skill/{outputs/, grading.json, timing.json}
    │   └── without_skill/ (or old_skill/) with the same contents
    ├── benchmark.json
    └── benchmark.md
```

A run directory is one that holds `outputs/`, `grading.json` and `timing.json`. If you run a configuration more than once, nest the runs as `with_skill/run-1/`, `run-2/`, and so on.

### Step 1: Spawn all runs, with the skill and the baseline, in the same turn

For each test case, spawn two subagents in the same turn, one with the skill and one without, so everything finishes around the same time.

With-skill run:

```
Execute this task:
- Skill path: ~/.agents/skills/<name>
- Task: <eval prompt>
- Input files: <full paths, or "none">
- Save outputs to: ~/.agents/skill-workspaces/<name>/iteration-<N>/<case-name>/with_skill/outputs/
- Outputs to save: <what the user cares about>
```

Baseline run: the same prompt with no skill path, saved to `without_skill/outputs/`. When improving an existing skill, first snapshot it with `cp -r <skill> ~/.agents/skill-workspaces/<name>/skill-snapshot/`, then point the baseline at the snapshot and save to `old_skill/outputs/`.

In each case directory, write `eval_metadata.json` fresh for every iteration. Without it, the viewer shows "(No prompt found)".

```json
{
  "eval_name": "<case-name>",
  "prompt": "<task prompt without settings>",
  "assertions": []
}
```

### Step 2: Draft assertions while the runs are in progress

Use the waiting time to draft objectively checkable assertions with descriptive names, and explain them to the user. Word each one about the result itself, such as "summary.md states a total revenue of 693.5", rather than about where the workflow saved it. Save one file per assertion in the case's `graders/` folder, delete the placeholder, and mirror the sentences into `eval_metadata.json` `assertions`. Leave subjective qualities to human review instead of forcing assertions onto them, and keep the placeholder for those tests.

### Step 3: Capture timing as each run completes

Each subagent completion notification includes `total_tokens` and `duration_ms`. Save them immediately to `timing.json` in the run directory, because this is the only chance to capture them:

```json
{ "total_tokens": 84852, "duration_ms": 23332, "total_duration_seconds": 23.3 }
```

### Step 4: Grade, aggregate, and launch the viewer

1. **Grade.** Spawn a grader subagent that reads [agents/grader.md](agents/grader.md), or grade inline. Write `grading.json` per run, with an `expectations` array that uses exactly the fields `text`, `passed` and `evidence`. Check assertions with a script wherever you can.
2. **Aggregate.**
   ```bash
   cd ~/.agents/skills/agent-skill-creator
   python3 -m scripts.aggregate_benchmark ~/.agents/skill-workspaces/<name>/iteration-N --skill-name <name>
   ```
   Put each with-skill configuration before its baseline.
3. **Analyst pass.** Using the "Analyzing Benchmark Results" section of [agents/analyzer.md](agents/analyzer.md), look for assertions that pass regardless of configuration (they don't discriminate), high-variance evals, and time and token tradeoffs. Append your notes to `notes` in `benchmark.json`.
4. **Launch the viewer before you form your own opinions, so the human sees the results as early as possible.**
   ```bash
   nohup python3 ~/.agents/skills/agent-skill-creator/eval-viewer/generate_review.py \
     ~/.agents/skill-workspaces/<name>/iteration-N \
     --skill-name "<name>" \
     --benchmark ~/.agents/skill-workspaces/<name>/iteration-N/benchmark.json \
     > /dev/null 2>&1 &
   VIEWER_PID=$!
   ```
   For iteration 2 and later, add `--previous-workspace ~/.agents/skill-workspaces/<name>/iteration-<N-1>`. In a headless environment, use `--static <out.html>`. Clicking "Submit All Reviews" then downloads `feedback.json`, which you copy into the workspace.
5. **Tell the user:** "I've opened the results in your browser. 'Outputs' lets you click through each test case and leave feedback, and 'Benchmark' shows the numbers. Come back here when you're done."

### Step 5: Read the feedback

Read `feedback.json` (`reviews[].run_id`, `.feedback`). An empty entry means the user was happy with that run. Focus on the specific complaints. Kill the viewer with `kill $VIEWER_PID` when you're done.

---

## Improving the skill

1. **Generalize from the feedback.** The skill will run on far more prompts than these few examples. Avoid fiddly changes that overfit to them. If a problem persists, try a different framing, metaphor or pattern rather than adding more MUSTs.
2. **Keep it lean.** Read the transcripts, not just the outputs. If the skill makes the agent waste effort, cut the part that causes it.
3. **Explain the why.** Even when feedback is terse, understand what the user actually needs and pass that understanding on in the instructions.
4. **Bundle repeated work.** If every run wrote a similar helper script, write it once in `scripts/` and tell the skill to use it.

Write a revision, reread it fresh, improve it, and validate. Then rerun every case into `iteration-<N+1>/`, including baselines. A new skill is always compared against `without_skill`. For an existing skill, compare against either the original or the previous iteration, whichever is more informative. Relaunch the viewer with `--previous-workspace`. Stop when the user is happy, the feedback is all empty, or progress stalls.

## Advanced: blind comparison

To compare two versions rigorously, give both outputs to an independent agent without labels, using [agents/comparator.md](agents/comparator.md), then analyze the winner with [agents/analyzer.md](agents/analyzer.md). This is optional, and the human review loop is usually enough.

---

## Description optimization

Once the skill is in good shape, offer to optimize its description for triggering accuracy. Read [agentskills-optimizing-descriptions.md](references/agentskills-optimizing-descriptions.md) first.

### 1. Generate trigger eval queries

Write 20 realistic queries, 8–10 that should trigger the skill and 8–10 that shouldn't:

```json
[{ "query": "the user prompt", "should_trigger": true }]
```

Make them concrete and detailed, the way real users write: file paths, column names, a bit of backstory, casual phrasing, typos, mixed lengths. For example, "ok so my boss sent me 'Q4 sales final FINAL v2.xlsx' and wants a profit margin % column, revenue is col C and costs D i think" rather than "Format this data".

- **Should trigger:** use different phrasings of the intent, cases where the user doesn't name the skill's domain, unusual uses, and cases where this skill competes with another one and should win.
- **Should not trigger:** use near-misses that share keywords but need something else. Avoid obviously unrelated queries, because they don't test anything.

Agents only consult skills for tasks they can't trivially do themselves, so one-step queries make poor tests.

### 2. Review with the user

Fill [assets/eval_review.html](assets/eval_review.html). Replace `__EVAL_DATA_PLACEHOLDER__` with the raw JSON array, `__SKILL_NAME_PLACEHOLDER__` with the skill name and `__SKILL_DESCRIPTION_PLACEHOLDER__` with the current description. Write the result to the scratchpad directory and `open` it. The user edits the queries and clicks "Export Eval Set". The file downloads to `~/Downloads/eval_set.json`; take the most recent copy if there are several.

### 3. Run the optimization loop in the background

```bash
cd ~/.agents/skills/agent-skill-creator
python3 -m scripts.run_loop \
  --eval-set ~/.agents/skill-workspaces/<name>/trigger-eval.json \
  --skill-path ~/.agents/skills/<name> \
  --model <model id powering this session> \
  --max-iterations 5 --verbose
```

The loop splits the queries 60/40 into train and held-out test sets and runs each query 3 times. It proposes improvements based on the failures and picks `best_description` by its test score, not its train score. Give the user progress updates while it runs.

### 4. Apply the result

Put `best_description` into the frontmatter, re-validate (it must stay at or under 1024 characters), and show the user the before and after descriptions with their scores.

---

## Packaging for claude.ai or the Skills API (optional)

Skills in `~/.agents/skills` already load in Claude Code. Package one only if the user wants to upload it to claude.ai or the API:

```bash
cd ~/.agents/skills/agent-skill-creator
uv run -q --with pyyaml python -m scripts.package_skill ~/.agents/skills/<name> <output-dir>
```

Packaging enforces the portable spec. Remove any Claude Code–only frontmatter first, or keep a separate portable variant.

## Without subagents

If subagents aren't available, run each test case yourself, one at a time, by reading the skill and following it. Skip the baselines and the benchmark, show the outputs inline, and ask for feedback directly. It's less rigorous, but still a useful check.

---

## Checklist before calling a skill done

- [ ] It lives at `~/.agents/skills/<name>/SKILL.md`, unless the user chose another location.
- [ ] The validator passes for the intended target, and you've told the user whether it's portable or Claude Code–only.
- [ ] The description says what the skill does and when to use it, includes trigger keywords, and is at most 1024 characters.
- [ ] The body is under 500 lines, says when to read each reference, and keeps references one level deep.
- [ ] Scripts declare their dependencies, fail with helpful messages, and don't prompt interactively.
- [ ] The user has reviewed the test outputs, or explicitly opted out.
- [ ] There's no eval or workspace clutter inside the skill folder apart from `evals/`.
