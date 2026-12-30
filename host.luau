--!strict
local ui = tern.ui

local SCRIPT = tern.plugin.dir .. "/bin/base-diff"
local POLL_MS = 2000
local FILE_LINES = 5000
local NARROW = 90
local TONES = { M = "warning", A = "success", D = "error", R = "info" }
local LEGEND = { { { "j", "k" }, "files" }, { { "s" }, "split or unified" }, { { "g" }, "Git block" }, { { "r" }, "refresh" } }

type File = { path: string, status: string, note: string?, added: number, removed: number, hunks: string? }
type State = {
	root: string,
	base: string,
	branch: string?,
	against: string?,
	files: { File },
	raw: string?,
	error: string?,
	shown: { [string]: boolean },
	selected: string?,
	split: boolean,
	refresh: () -> (),
}

local function count(text: string, pattern: string): number
	local _, n = text:gsub(pattern, "")
	return n
end

local function clean(path: string): string
	return (path:gsub("\t$", ""):gsub('^"?[ab]/', ""):gsub('"$', ""))
end

local function parse_file(chunk: string): File
	local at = chunk:find("\n@@ ", 1, true)
	local head = if at then chunk:sub(1, at) else chunk .. "\n"
	local hunks = if at then chunk:sub(at) else nil
	local from = head:match("\n%-%-%- ([^\n]+)\n")
	local to = head:match("\n%+%+%+ ([^\n]+)\n") or head:match("\nrename to ([^\n]+)\n")
	local path = if to and to ~= "/dev/null" then to else from
	local renamed = head:match("\nrename from ([^\n]+)\n")
	local status = if renamed then "R"
		elseif head:find("\nnew file mode", 1, true) then "A"
		elseif head:find("\ndeleted file mode", 1, true) then "D"
		else "M"
	local note = if renamed then "renamed from " .. renamed
		elseif head:find("\nBinary files ", 1, true) then "binary"
		elseif head:find("\nold mode", 1, true) then "mode changed"
		else nil
	return {
		path = clean(path or head:match("^.- b/([^\n]+)\n") or "?"),
		status = status,
		note = note,
		added = if hunks then count(hunks, "\n%+") else 0,
		removed = if hunks then count(hunks, "\n%-") else 0,
		hunks = hunks and hunks:sub(2),
	}
end

local function parse(patch: string): { File }
	local files = {}
	local mark = "diff --git "
	local at = if patch:sub(1, #mark) == mark then 1 else nil
	while at do
		local after = patch:find("\n" .. mark, at, true)
		table.insert(files, parse_file(patch:sub(at, after or #patch)))
		at = after and after + 1
	end
	return files
end

local function alive(pane: number): boolean
	for _, p in tern.pane.list() do
		if p.pane == pane then
			return true
		end
	end
	return false
end

local function find(state: State, path: string?): number?
	for i, file in state.files do
		if file.path == path then
			return i
		end
	end
	return nil
end

local function position(state: State): number
	return find(state, state.selected) or 1
end

local function take(state: State, result: ProcessResult): boolean
	if result.status ~= 0 then
		local why = result.stderr:gsub("^base%-diff: ", ""):gsub("%s+$", "")
		local error = if result.timed_out then "git took longer than 60 seconds" else why
		local changed = state.error ~= error
		state.error, state.raw = error, nil
		return changed
	end
	if state.raw == result.stdout then
		return false
	end
	local branch, against, patch = result.stdout:match("^([^\n]*)\n([^\n]*)\n(.*)$")
	state.raw, state.error = result.stdout, nil
	state.branch, state.against = branch, against
	local at = position(state)
	state.files = parse(patch or "")
	if not find(state, state.selected) then
		local file = state.files[math.min(at, #state.files)]
		state.selected = file and file.path
	end
	return true
end

local function start(state: State, cx: BlockCx)
	local round = 0
	state.refresh = function()
		round += 1
		local mine = round
		local argv = { "sh", SCRIPT, "--print", state.root }
		if state.base ~= "" then
			table.insert(argv, "--base")
			table.insert(argv, state.base)
		end
		local began = tern.now()
		tern.process.run(argv, { timeout_ms = 60000 }, function(result)
			if mine ~= round or not alive(cx.pane) then
				return
			end
			if take(state, result) then
				cx:render()
			end
			tern.timer(math.max(POLL_MS, 4 * (tern.now() - began)), function()
				if mine == round and alive(cx.pane) then
					state.refresh()
				end
			end)
		end)
	end
	state.refresh()
end

local function file_name(path: string): { any }
	local folder, name = path:match("^(.*/)([^/]+)$")
	return if folder then { ui.span(folder, "muted"), ui.span(name) } else { ui.span(path) }
end

local function head(state: State): Node
	local title = { ui.span(state.branch or state.root:match("[^/]+$") or state.root, "title") }
	if state.raw then
		local added, removed = 0, 0
		for _, file in state.files do
			added += file.added
			removed += file.removed
		end
		table.insert(title, ui.span("   against " .. state.against .. " · ", "muted"))
		table.insert(title, ui.span(#state.files .. (if #state.files == 1 then " file" else " files"), "muted"))
		table.insert(title, ui.span("   +" .. added, "success"))
		table.insert(title, ui.span(" −" .. removed, "error"))
	end
	return ui.node("row", { key = "head", justify = "between", align = "center" }, {
		ui.node("text", { key = "title", spans = title }),
		ui.node("row", { key = "end", gap = "sm", align = "center" }, {
			ui.node("buttons", { key = "mode", label = "Diff layout" }, {
				ui.button("Unified", { on = not state.split, actions = { click = "unified" } }),
				ui.button("Split", { on = state.split, actions = { click = "split" } }),
			}),
			ui.button("Git block", { key = "git", icon = "branch", keys = { "g" }, actions = { click = "git" } }),
		}),
	})
end

local function file_list(state: State): Node
	local rows = {}
	for _, file in state.files do
		table.insert(rows, {
			id = file.path,
			title = file.path,
			cells = {
				status = { badge = { text = file.status, tone = TONES[file.status] } },
				path = file_name(file.path),
				added = if file.added > 0 then { ui.span("+" .. file.added, "success") } else "",
				removed = if file.removed > 0 then { ui.span("−" .. file.removed, "error") } else "",
			},
		})
	end
	return ui.node("table", {
		key = "files",
		selectable = true,
		selected = state.selected,
		cols = {
			{ id = "status", priority = 8 },
			{ id = "path", grow = 1, truncate = "middle", priority = 9 },
			{ id = "added", align = "end", priority = 7 },
			{ id = "removed", align = "end", priority = 6 },
		},
		rows = rows,
	})
end

local function file_diff(state: State, file: File): Node
	local lines = file.added + file.removed
	local name = file_name(file.path)
	name[#name] = ui.span(file.path:match("[^/]+$") or file.path, "strong")
	if file.note then
		table.insert(name, ui.span("   " .. file.note, "muted"))
	end
	local body: Node
	if not file.hunks then
		body = ui.node("empty", { key = "none", variant = "inline", text = "No text changes to show" })
	elseif lines > FILE_LINES and not state.shown[file.path] then
		body = ui.node("empty", { key = "large", icon = "file", title = "Large diff", text = lines .. " changed lines" }, {
			ui.button("Show diff", { actions = { click = "show" } }),
		})
	else
		body = ui.node("diff", {
			key = "diff",
			text = file.hunks,
			path = file.path,
			mode = if state.split then "split" else "unified",
		})
	end
	return ui.node("col", { key = file.path, gap = "md" }, { ui.node("text", { key = "name", spans = name }), body })
end

local function body(state: State, cols: number): Node
	if state.error then
		return ui.card("Could not read the diff", {
			ui.button("Retry", { key = "end", icon = "repeat", keys = { "r" }, actions = { click = "refresh" } }),
			ui.code(state.error),
		}, { key = "body", icon = "branch", tone = "error", ["end"] = "main.body.end" })
	end
	if not state.raw then
		return ui.node("shimmer", { key = "body", text = "Reading changes…" })
	end
	local file = state.files[position(state)]
	if not file then
		return ui.node("empty", {
			key = "body",
			icon = "check",
			title = "No changes against " .. state.against,
			text = "New edits and commits show up here on their own.",
			grow = 1,
		})
	end
	if cols < NARROW then
		return ui.node("split", { key = "stacked", dir = "col", sizes = { 0.3, 0.7 }, grow = 1 }, {
			file_list(state),
			file_diff(state, file),
		})
	end
	return ui.node("split", { key = "beside", sizes = { 0.72, 0.28 }, min = { "40ch", "24ch" }, grow = 1 }, {
		file_diff(state, file),
		file_list(state),
	})
end

local function legend(): Node
	local spans = {}
	for _, entry in LEGEND do
		for _, key in entry[1] do
			table.insert(spans, ui.span(key, "key"))
		end
		table.insert(spans, ui.span(" " .. entry[2] .. "   ", "muted"))
	end
	return ui.node("text", { key = "keys", spans = spans })
end

local function act(state: State, name: string, cx: BlockCx, window: string?)
	if name == "refresh" then
		state.refresh()
	elseif name == "unified" or name == "split" then
		state.split = name == "split"
	elseif name == "show" and state.selected then
		state.shown[state.selected] = true
	elseif name == "git" then
		cx:open("base-diff://git" .. state.root:gsub("[^%w/._~-]", function(c)
			return string.format("%%%02X", c:byte())
		end), { window = window })
	end
end

local KEYS = { r = "refresh", g = "git" }
local STEPS = { j = 1, down = 1, k = -1, up = -1 }

tern.block.define("diff", {
	font = "sans",
	init = function(cx, args, saved)
		local state: State = {
			root = args[1] or cx.cwd or "",
			base = if saved then saved.base else args[2] or "",
			split = saved ~= nil and saved.split == true,
			files = {},
			shown = {},
			refresh = function() end,
		}
		start(state, cx)
		return state
	end,
	title = function(state)
		return if state.branch then state.branch .. " against " .. state.against else nil
	end,
	view = function(state, cx)
		return {
			main = ui.col({ head(state), body(state, cx.cols) }),
			dock = ui.row({ legend() }),
		}
	end,
	key = function(state, key, cx)
		if key.ctrl or key.alt or key.meta then
			return false
		end
		if STEPS[key.name] then
			local file = state.files[position(state) + STEPS[key.name]]
			state.selected = if file then file.path else state.selected
		elseif key.name == "s" then
			state.split = not state.split
		elseif KEYS[key.name] then
			act(state, KEYS[key.name], cx)
		else
			return false
		end
		return true
	end,
	event = function(state, ev, cx)
		if ev.ev == "select" then
			state.selected = ev.item
		elseif ev.ev == "action" and ev.act == "base" then
			state.base = ev.value or ""
			state.refresh()
		elseif ev.ev == "action" then
			act(state, ev.act, cx, ev.window)
		end
	end,
	save = function(state)
		return { base = state.base, split = state.split }
	end,
})
