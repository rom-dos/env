-- tmux-style "last session" (switch-client -l) for Rex.
--
-- Rex's built-in session.recent doesn't work reliably, and the server doesn't
-- emit an event when the app switches sessions, so this keeps its own history.
--
-- State is two session IDs: `current` (where we last saw you) and `last` (where
-- you were before that). We only "see" you when one of the actions below runs,
-- via ctx.session_id, so every action first reconciles: if you're somewhere
-- other than `current`, you switched without us noticing (picker, palette,
-- sidebar click, a script calling session.select...), so `current` becomes
-- `last` and the session you're actually in becomes `current`.
--
-- So switches don't need to go through a wrapper to count. The one case it
-- can't see is two or more untracked hops in a row (A -> B -> C without running
-- any of these actions in B): "last" from C then goes to A, not B.

local M = {}

-- Kept in a file so the history survives config reloads.
local state_file = os.getenv("HOME") .. "/Library/Caches/rex-last-session"

local function nonempty(s)
	if s == nil or s == "" then
		return nil
	end
	return s
end

-- File format: line 1 = current, line 2 = last. The old single-line file
-- (just `last`) is read as last with an unknown current.
local function load()
	local f = io.open(state_file, "r")
	if not f then
		return {}
	end
	local a = nonempty(f:read("*l"))
	local b = nonempty(f:read("*l"))
	f:close()
	if b == nil then
		return { last = a }
	end
	return { current = a, last = b }
end

local function save(state)
	local f = io.open(state_file, "w")
	if f then
		f:write(state.current or "", "\n", state.last or "", "\n")
		f:close()
	end
end

-- IDs of sessions that still exist, or nil if the server can't be asked.
local function live_sessions()
	local ok, r = pcall(rex.call, "session.list")
	if not ok or not r or not r.sessions then
		return nil
	end
	local live = {}
	for _, s in ipairs(r.sessions) do
		live[s.session_id] = true
	end
	return live
end

-- Bring the state in line with where you actually are. Sessions that have
-- been closed since we recorded them are forgotten, so a closed session never
-- becomes the "last" one to jump back to.
local function observe(state, here)
	local live = live_sessions()
	if live then
		if state.current and not live[state.current] then
			state.current = nil
		end
		if state.last and not live[state.last] then
			state.last = nil
		end
	end
	if not here then
		return
	end
	if state.current and state.current ~= here then
		state.last = state.current
	end
	state.current = here
end

function M.setup(opts)
	opts = opts or {}

	rex.action({
		name = "session_last",
		title = "Go to Last Session",
		description = "Toggle between this session and the one you were in before it.",
		category = "Session",
		keywords = "session last recent previous toggle alternate tmux",
		run = function(ctx)
			local state = load()
			observe(state, ctx.session_id)
			local target = state.last
			if not target or target == ctx.session_id then
				save(state)
				error("No previous session recorded yet", 0)
			end
			state.last, state.current = state.current, target
			save(state)
			rex.client.queue("session.select", { session_id = target })
		end,
	})

	-- Switchers that note where you are before handing off to the real action.
	-- They don't record a switch themselves: the picker can be cancelled or
	-- land on the same session, so the next action works out what happened.
	local wrapped = {
		{ "session_switch_tracked", "Change Session… (tracked)", "session.switch" },
		{ "session_next_tracked", "Next Session (tracked)", "session.next" },
		{ "session_previous_tracked", "Previous Session (tracked)", "session.previous" },
	}
	for _, w in ipairs(wrapped) do
		local name, title, builtin = w[1], w[2], w[3]
		rex.action({
			name = name,
			title = title,
			category = "Session",
			run = function(ctx)
				local state = load()
				observe(state, ctx.session_id)
				save(state)
				rex.client.queue(builtin)
			end,
		})
	end
end

return M
