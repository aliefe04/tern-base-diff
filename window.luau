--!strict
local SCRIPT = tern.plugin.dir .. "/bin/base-diff"

local function branch_review(cx: WindowCx, root: string, branch: string): number?
	for _, p in cx.session:panes() do
		local review = cx.git:review(p.pane)
		if review and review.repo == root and review.source.kind == "branch" and review.source.tip == branch then
			return p.pane
		end
	end
	return nil
end

local function name_tab(cx: WindowCx, pane: number, name: string)
	local tab = cx.session:tab_of(pane)
	if tab and name ~= "" then
		cx.layout:name_tab(tab, name)
	end
end

local function open_step(cx: WindowCx, root: string, branch: string, name: string, focus: boolean, reply: (string) -> ())
	local pane = branch_review(cx, root, branch)
	if pane then
		name_tab(cx, pane, name)
		if focus then
			cx.layout:focus(pane)
		end
		reply("shown")
		return
	end
	cx.git:open(root, { how = "glimpse" }):next(function(block, err, after)
		if not block then
			reply("error: " .. tostring(err))
			return
		end
		after.layout:focus(block)
		reply("ready")
	end)
end

local function keep_step(cx: WindowCx, root: string, branch: string, name: string, focus: boolean, reply: (string) -> ())
	local pane = branch_review(cx, root, branch)
	if not pane then
		reply("error: the review closed before it could move to its tab")
		return
	end
	local tab, why = cx.layout:move_to_new_tab(pane, nil, { focus = focus })
	if not tab then
		reply("error: " .. tostring(why))
		return
	end
	name_tab(cx, pane, name)
	reply("shown")
end

local STEPS = { open = open_step, keep = keep_step }

tern.route.open(function(req, cx)
	if req.origin ~= "cli" or req.path:sub(-10) ~= ".base-diff" then
		return nil
	end
	local step, root, branch, name, focus =
		tern.fs.read(req.path, 65536):match("^(%l+)\n([^\n]+)\n([^\n]+)\n([^\n]*)\n([01])\n$")
	local run = STEPS[step]
	if not run then
		return nil
	end
	-- `tern open` puts focus back when this returns, so the step runs after it.
	tern.timer(1, function(later)
		run(later or cx, root, branch, name, focus == "1", function(text)
			tern.fs.write(req.path .. ".reply", text)
		end)
	end)
	return { handled = true }
end)

local function quote(text: string): string
	return "'" .. text:gsub("'", "'\\''") .. "'"
end

tern.command({
	id = "open",
	title = "Review branch against…",
	description = "Open Tern's review of the focused branch against a base you pick",
	icon = "diff",
	run = function(cx)
		cx.git:repo("@focused"):next(function(repo, err, at_repo)
			if err then
				at_repo:toast("error", "No Git repository in the focused pane", tostring(err))
				return
			end
			at_repo.git:branches(repo.root):next(function(branches, why, at_branches)
				if why then
					at_branches:toast("error", "Could not list branches", tostring(why))
					return
				end
				local items = { { label = "Default branch", detail = "the one origin/HEAD names now", base = "" } }
				for _, branch in branches do
					if not branch.current then
						table.insert(items, { label = branch.name, base = branch.name })
					end
				end
				at_branches:pick({ items = items, placeholder = "Compare with", icon = "branch" }):next(function(item, _, picked)
					if not item then
						return
					end
					local base = if item.base == "" then "" else " --base " .. quote(item.base)
					local command = `{quote(SCRIPT)} {quote(repo.root)}{base} --focus`
					local tab = picked.layout:new_tab({
						cwd = repo.root,
						command = `{command} || \{ printf 'Press Return to close. '; read -r _; }`,
					}, { focus = true })
					local at_tab = tab and picked.session:tab_of(tab)
					if at_tab then
						picked.layout:name_tab(at_tab, "Base Diff")
					end
				end)
			end)
		end)
	end,
})
