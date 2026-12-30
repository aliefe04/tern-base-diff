--!strict
local KIND = "base-diff.diff"

local function show(cx: WindowCx, root: string, base: string, name: string, focus: boolean)
	local pane: number?
	for _, p in cx.session:panes() do
		if p.block == KIND and p.cwd == root then
			pane = p.pane
			break
		end
	end
	if pane then
		cx.session:event(pane, { ev = "action", act = "base", value = base })
		if focus then
			cx.layout:focus(pane)
		end
	else
		pane = cx.layout:new_tab({ cwd = root, block = KIND, args = { root, base } }, { focus = focus })
	end
	local tab = pane and cx.session:tab_of(pane)
	if tab and name ~= "" then
		cx.layout:name_tab(tab, name)
	end
end

tern.route.open(function(req, cx)
	if req.origin ~= "cli" or req.path:sub(-10) ~= ".base-diff" then
		return nil
	end
	local root, base, name, focus = tern.fs.read(req.path, 65536):match("^([^\n]+)\n([^\n]*)\n([^\n]*)\n([01])\n$")
	if not root then
		return nil
	end
	show(cx, root, base, name, focus == "1")
	return { handled = true }
end)

tern.route.link(function(link, cx)
	local path = link.url:match("^base%-diff://git(/.+)$")
	if not path then
		return nil
	end
	local root = path:gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16) :: number)
	end)
	cx.git:open(root, { how = "beside" }):next(function(_, err, after)
		if err then
			after:toast("error", "Could not open the Git block", tostring(err))
		end
	end)
	return { handled = true }
end)

tern.command({
	id = "open",
	title = "Show branch diff",
	description = "Diff the focused folder against a base branch you pick",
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
				local items = { { label = "Default branch", detail = "origin's default, else main or master", base = "" } }
				for _, branch in branches do
					if not branch.current then
						table.insert(items, { label = branch.name, base = branch.name })
					end
				end
				at_branches:pick({ items = items, placeholder = "Compare with", icon = "branch" }):next(function(item, _, picked)
					if item then
						show(picked, repo.root, item.base, "", true)
					end
				end)
			end)
		end)
	end,
})
