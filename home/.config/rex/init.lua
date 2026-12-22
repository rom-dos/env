-- Herdr-style keys: press f12, release it, then press the action key.
-- Keys use unshifted names (US layout), with explicit shift modifiers.
-- Escape cancels a pending prefix. Reload with: rex config reload
-- Rex-only actions and the client's existing shortcuts are left unchanged.

require("plannotator.annotate").setup({ placement = "popup" })

-- Rex tabs correspond to Herdr tabs.
rex.bind("f12>c", "client.tab.new")
rex.bind("f12>n", "client.tab.next")
rex.bind("f12>p", "client.tab.previous")
rex.bind("f12>shift+t", "client.tab.rename")
rex.bind("f12>shift+x", "client.tab.close")
for index = 1, 9 do
	rex.bind("f12>" .. index, "client.tab.goto", { index = index })
end

-- Panes: split, select, zoom, close, and break out into a new tab.
rex.bind("f12>v", "pane.split", { direction = "right" })
rex.bind("f12>-", "pane.split", { direction = "down" })
rex.bind("f12>tab", "pane.focus_next")
rex.bind("f12>shift+tab", "pane.focus_previous")
rex.bind("f12>shift+p", "pane.rename")
rex.bind("f12>z", "pane.zoom")
rex.bind("f12>x", "pane.close")
rex.bind("f12>shift+1", "pane.move_to_new_tab") -- !

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("f12>" .. key, "pane.focus", { direction = direction })
end

-- Keep tmux's resize shortcuts as a fallback for Herdr's resize mode.
for _, direction in ipairs({ "left", "right", "up", "down" }) do
	-- Ctrl+arrow resizes one step, Alt+arrow resizes five.
	-- Each resize requires the prefix (no tmux-style repeat timer).
	rex.bind("f12>ctrl+" .. direction, "pane.resize", {
		direction = direction,
		amount = 1,
	})
	rex.bind("f12>alt+" .. direction, "pane.resize", {
		direction = direction,
		amount = 5,
	})
end

-- Rex sessions correspond to Herdr workspaces.
-- Switchers are the "_tracked" wrappers from last_session.lua so that
-- f12 L (tmux's last-session key) knows where to go back to.
require("last_session").setup()
rex.bind("f12>s", "session_switch_tracked")
rex.bind("f12>shift+n", "session.new")
rex.bind("cmd+shift+k", "session.rename")
rex.bind("f12>shift+d", "session.close")
-- Herdr has no default workspace-cycle keys; retain the tmux shortcuts.
rex.bind("f12>shift+9", "session_previous_tracked") -- (
rex.bind("f12>shift+0", "session_next_tracked") -- )
rex.bind("f12>a", "session_last") -- L

-- Worktrees via worktrunk.
-- Each picker opens in a floating pane; each worktree opens as its own session.
require("worktrunk").setup({
	merge_flags = { "--no-squash" },
})
rex.bind("f12>w", "worktree_switch_current")
rex.bind("f12>d", "worktree_remove")
rex.bind("f12>shift+m", "worktree_merge")

-- Repo sessions: pick a work repo in a floating fzf picker and open it as
-- its own session (named after the dir), on the repo's branch, freshly pulled.
-- Repos are listed in ~/.work-repos (not committed), one "<path> [branch]" per
-- line; blank lines and # comments are ignored.
local work_repos = {}
local work_repos_file = io.open(os.getenv("HOME") .. "/.work-repos", "r")
if work_repos_file then
	for line in work_repos_file:lines() do
		local path, branch = line:match("^%s*([^%s#]%S*)%s*(%S*)")
		if path then
			work_repos[#work_repos + 1] = {
				path = path:gsub("^~", os.getenv("HOME")),
				branch = branch ~= "" and branch or nil,
			}
		end
	end
	work_repos_file:close()
end
require("repo_session").setup({ paths = work_repos })
rex.bind("f12>f", "repo_session")

-- Shared UI actions.
rex.bind("cmd+,", "client.settings")
rex.bind("f12>b", "client.sidebar.toggle")
rex.bind("f12>shift+r", "client.config.reload")

-- Scrollback/copy mode and paste from the clipboard (tmux fallbacks).
rex.bind("f12>[", "pane.copy_mode.enter")
rex.bind("f12>]", "pane.paste")

-- Send a literal f12 to the terminal (including nested tmux).
rex.bind("f12>f12", "pane.send_key", { key = "f12" })

rex.bind("cmd+r", "client.mode.enter", { name = "resize" })

rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/l", "pane.resize", { direction = "right" })
rex.bind("resize/j", "pane.resize", { direction = "up" })
rex.bind("resize/k", "pane.resize", { direction = "down" })
