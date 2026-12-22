--[[

Repo sessions for Rex: pick a repository from a fixed list in a floating fzf
picker and open it as its own session (named after the repo's directory),
checked out on its branch (develop by default) and freshly pulled.

* Required from init.lua, it defines the `repo_session` action (see M.setup),
which opens a floating pane running this same file as a `rex do` script.

* Run by `rex do` in that floating pane, it shows the picker, opens or switches
to the session, and exits, which closes the floating pane.

If a session with the repo's name already exists it is selected as is, without
checking out or pulling again.

--]]

local M = {}

local SHELL_FLAVOR = "com.superlogical.terminal.shell"

M.defaults = {
	-- Floating picker pane, as { x, y, w, h } fractions of the window.
	bounds = { 0.25, 0.2, 0.5, 0.6 },
	-- Repos offered by the picker: absolute paths, or { path = ..., branch = ... }
	-- to override the branch. The session takes the path's basename.
	paths = {},
	-- Branch checked out (and pulled) in a new session, unless the entry sets one.
	branch = "develop",
}

local function trim(s)
	return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function basename(p)
	return (p:gsub("/+$", ""):match("([^/]+)$")) or p
end

local function shell_quote(s)
	return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function fail(msg)
	io.write("\27[31m", msg, "\27[0m\n\npress any key to close")
	io.flush()
	rex.exec({ "bash", "-c", "read -rsn1 </dev/tty" })
end

local function find_session(label)
	local list = rex.call("session.list")
	for _, s in ipairs((list and list.sessions) or {}) do
		if s.label == label then
			return s.session_id
		end
	end
end

---------------------------------------------------------------------------
-- Script (runs in the floating pane)
---------------------------------------------------------------------------

function M.script(a)
	-- Calls on other sessions (finding, creating) need this.
	rex.call("session.attach_all", { event_scope = "session" })

	local names, by_name = {}, {}
	for _, entry in ipairs(a.paths or {}) do
		local repo = type(entry) == "table" and entry or { path = entry }
		local name = basename(repo.path)
		if not by_name[name] then
			names[#names + 1] = name
			by_name[name] = { path = repo.path, branch = repo.branch or a.branch }
		end
	end
	if #names == 0 then
		return fail("no repos configured (see ~/.work-repos)")
	end

	local r = rex.exec({
		"fzf",
		"--reverse",
		"--info=inline",
		"--border=none",
		"--margin=0",
		"--prompt=repo ❯ ",
		"--header=↵ open session (checkout + pull) · esc cancel",
	}, { cwd = os.getenv("HOME"), stdin = table.concat(names, "\n") .. "\n" })
	if not (r and r.ok) then
		return -- esc / no match
	end
	local name = trim(r.stdout)
	local repo = by_name[name]
	if not repo then
		return
	end
	local dir = repo.path

	local sid = find_session(name)
	if not sid then
		local q = shell_quote(dir)
		local created, err = rex.call("session.create", {
			label = name,
			initial_windows = {
				{
					window_label = name,
					layout = rex.layout.block({
						flavor = SHELL_FLAVOR,
						options = {
							cwd = dir,
							initial_input = "cd "
								.. q
								.. " && git checkout "
								.. shell_quote(repo.branch)
								.. " && git pull\n",
						},
					}),
				},
			},
		})
		if not created then
			return fail("failed to create session: " .. tostring(err))
		end
		sid = created.session_id
	end

	local ok, err = pcall(rex.client.queue, "session.select", { session_id = sid })
	if not ok then
		fail("Opened session '" .. name .. "', but Rex.app refused to switch to it:\n" .. tostring(err))
	end
end

---------------------------------------------------------------------------
-- Config: the action that opens the floating picker
---------------------------------------------------------------------------

local function script_path()
	local src = debug.getinfo(1, "S").source or ""
	local p = src:match("^@(/.+)$")
	if p then
		return p
	end
	local base = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
	return base .. "/rex/repo_session.lua"
end

-- Define the action. OPTS overrides M.defaults.
function M.setup(opts)
	local o = {}
	for k, v in pairs(M.defaults) do
		o[k] = v
	end
	for k, v in pairs(opts or {}) do
		o[k] = v
	end

	rex.action({
		name = "repo_session",
		title = "Session: open repo (checkout + pull)",
		category = "Session",
		keywords = "repo session work develop checkout pull",
		run = function()
			local args = { repo_session = true, paths = o.paths, branch = o.branch }
			local home = os.getenv("HOME")
			local _, err = rex.session.new_layer({
				bounds = o.bounds,
				focus = true,
				layout = rex.layout.block({
					flavor = SHELL_FLAVOR,
					label = "Open repo session",
					options = {
						cwd = home,
						command = { "rex", "do", script_path(), "--args", rex.json.encode(args) },
					},
				}),
			})
			if err ~= nil then
				error(err, 0)
			end
		end,
	})
end

-- Run by `rex do` (rex.args is only set in scripts): do the work.
if rex.args ~= nil and rex.args.repo_session then
	M.script(rex.args)
end

return M
