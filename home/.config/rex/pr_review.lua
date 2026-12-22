--[[

PR review tab: create (or reuse) a worktree for one pull request and open it
as a new tab in an existing session, with the worktrunk.lua layout:

  ┌──────────────┬──────────────┐
  │ install/build│              │
  │ (30%)        │  claude      │
  ├──────────────┤  (40%)       │
  │ shell (70%)  │  + prompt    │
  └──────────────┴──────────────┘

Run with `rex do`, non-interactively (used by the review-stack skill):

  rex do ~/.config/rex/pr_review.lua --args '{
    "repo": "/path/to/repo",          -- any checkout of the repository
    "session_id": "session:...",      -- session to add the tab to
    "pr": 123,                        -- informational, echoed back
    "head": "feature/SOFT-1-foo",  -- the PR's head branch on origin
    "branch": "SOFT-1-pr-review",  -- review branch/worktree to create
    "label": "SOFT-1 #123",        -- tab label (default: branch)
    "prompt": "...",                  -- first prompt for claude (one line)
    "yes": false,                     -- pass --yes to wt (approve project hooks)
    "focus": false                    -- make the new tab active
  }'

Prints a JSON object: path, branch, action (created | reused), synced,
window_id and block_ids { setup, shell, agent }. Fails with an error (and a
non-zero exit) when worktrunk or git fail, without opening a tab.

--]]

local function trim(s)
	return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function shquote(s)
	return "'" .. (s:gsub("'", "'\\''")) .. "'"
end

local function here()
	local src = debug.getinfo(1, "S").source or ""
	local p = src:match("^@(/.+)$")
	if p then
		return (p:match("^(.*)/[^/]*$"))
	end
	return (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/rex"
end

local function exec(argv, cwd)
	local r = rex.exec(argv, { cwd = cwd })
	if not (r and r.ok) then
		local msg = trim((r and r.stderr) or "") .. "\n" .. trim((r and r.stdout) or "")
		error(table.concat(argv, " ") .. " failed:\n" .. trim(msg), 0)
	end
	return trim(r.stdout)
end

local function try(argv, cwd)
	local r = rex.exec(argv, { cwd = cwd })
	return r and r.ok, r and trim(r.stdout)
end

-- The worktree already checked out on BRANCH, if any.
local function existing_worktree(repo, branch)
	local out = exec({ "git", "worktree", "list", "--porcelain" }, repo)
	local path
	for line in (out .. "\n"):gmatch("([^\n]*)\n") do
		local p = line:match("^worktree (.+)$")
		if p then
			path = p
		end
		if line == "branch refs/heads/" .. branch then
			return path
		end
	end
end

local a = rex.args or {}
for _, k in ipairs({ "repo", "session_id", "head", "branch", "prompt" }) do
	if type(a[k]) ~= "string" or a[k] == "" then
		error("missing required arg: " .. k .. " (see the header of pr_review.lua)", 0)
	end
end
if a.prompt:find("\n", 1, true) then
	error("prompt must be a single line: it is typed into the shell", 0)
end

local remote_head = "origin/" .. a.head
exec({ "git", "fetch", "--quiet", "origin", a.head }, a.repo)

local path = existing_worktree(a.repo, a.branch)
local action, synced = "created", true
if path then
	-- Bring a reused review worktree up to the PR's tip, but only when that
	-- loses nothing: a clean tree whose HEAD is behind (or at) the PR head.
	action = "reused"
	local clean = exec({ "git", "status", "--porcelain", "--untracked-files=no" }, path) == ""
	local behind = try({ "git", "merge-base", "--is-ancestor", "HEAD", remote_head }, path)
	if clean and behind then
		exec({ "git", "merge", "--quiet", "--ff-only", remote_head }, path)
	else
		synced = false
	end
else
	local argv = { "wt", "switch", "--create", a.branch, "--base", remote_head, "--no-cd", "--format=json" }
	if a.yes then
		argv[#argv + 1] = "--yes"
	end
	local r = rex.exec(argv, { cwd = a.repo, stdin = "" })
	if not (r and r.ok) then
		error(
			'wt switch failed (if it asks to approve project hooks, rerun with "yes": true):\n'
				.. trim((r and r.stderr) or "")
				.. "\n"
				.. trim((r and r.stdout) or ""),
			0
		)
	end
	local res = rex.json.decode(r.stdout) or {}
	path = res.path or existing_worktree(a.repo, a.branch)
	if not path then
		error("worktrunk returned no worktree path for " .. a.branch, 0)
	end
end
path = exec({ "realpath", path })

-- Same layout as a worktrunk session; no dev server (several review tabs
-- would fight over its port), and claude starts with the review prompt.
local wt = dofile(here() .. "/worktrunk.lua")
local opts = {}
for k, v in pairs(wt.defaults) do
	opts[k] = v
end
opts.layout = true
opts.dev_script = false
opts.agent_command = "cl " .. shquote(a.prompt)
local layout = wt.layout(path, opts)

local view = rex.call("session.view", { session_id = a.session_id })
local previous_window = view and view.active_window_id

local created, err = rex.call("session.new_window", {
	session_id = a.session_id,
	window_label = a.label or a.branch,
	layout = layout,
	focus = a.focus == true,
})
if not created then
	error("failed to open the tab: " .. tostring(err), 0)
end
-- new_window activates the tab even with focus = false, so put the
-- orchestrating tab back in front.
if a.focus ~= true and previous_window then
	rex.call("session.focus_window", { session_id = a.session_id, window_id = previous_window })
end
local ids = created.block_ids or {}

return {
	pr = a.pr,
	branch = a.branch,
	path = path,
	action = action,
	synced = synced,
	window_id = created.window_id,
	block_ids = { setup = ids[1], shell = ids[2], agent = ids[3] },
}
