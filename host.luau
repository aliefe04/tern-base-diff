--!strict
local ui = tern.ui

local SCRIPT = tern.plugin.dir .. "/bin/base-diff"
local POLL_MS = 2000
local FILE_LINES = 1500
local TOTAL_LINES = 6000

type File = { path: string, note: string?, added: number, removed: number, hunks: string? }
type State = {
	root: string,
	base: string,
	branch: string?,
	against: string?,
	files: { File },
	raw: string?,
	error: string?,
	shown: { [string]: boolean },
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
	local note = if renamed then "renamed from " .. renamed
		elseif head:find("\nnew file mode", 1, true) then "new"
		elseif head:find("\ndeleted file mode", 1, true) then "deleted"
		elseif head:find("\nold mode", 1, true) then "mode changed"
		else nil
	if head:find("\nBinary files ", 1, true) then
		note = if note then note .. ", binary" else "binary"
	end
	return {
		path = clean(path or head:match("^.- b/([^\n]+)\n") or "?"),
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
	state.branch, state.against, state.files = branch, against, parse(patch or "")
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

local function counts(added: number, removed: number): { any }
	return { ui.span("+" .. added, "success"), ui.span(" "), ui.span("-" .. removed, "error") }
end

local function file_card(file: File, open: boolean): Node
	local lines = file.added + file.removed
	local body: Node
	if not file.hunks then
		body = ui.text({ ui.span("No text changes to show.", "muted") })
	elseif open then
		body = ui.node("diff", { text = file.hunks, path = file.path })
	else
		body = ui.button("Show " .. lines .. " changed lines", {
			variant = "quiet",
			actions = { click = "show=" .. file.path },
		})
	end
	local meta = counts(file.added, file.removed)
	if file.note then
		table.insert(meta, ui.span("  " .. file.note, "muted"))
	end
	return ui.node("card", {
		key = file.path,
		head = file.path,
		meta = meta,
		collapsible = true,
		inset = open and file.hunks ~= nil,
	}, { body })
end

local function view(state: State): BlockView
	if state.error then
		return { main = ui.col({
			ui.text({ ui.span(state.error, "error") }),
			ui.text({ ui.span(state.root, "muted") }),
		}) }
	end
	if not state.raw then
		return { main = ui.col({ ui.text({ ui.span("Reading the diff", "muted") }) }) }
	end
	local added, removed, drawn = 0, 0, 0
	local cards = {}
	for _, file in state.files do
		local lines = file.added + file.removed
		added += file.added
		removed += file.removed
		local open = state.shown[file.path] or (lines <= FILE_LINES and drawn + lines <= TOTAL_LINES)
		if open then
			drawn += lines
		end
		table.insert(cards, file_card(file, open))
	end
	local summary = {
		ui.span(state.branch or "", "strong"),
		ui.span(" against ", "muted"),
		ui.span(state.against or "", "strong"),
		ui.span("  " .. #state.files .. (if #state.files == 1 then " file  " else " files  "), "muted"),
	}
	for _, span in counts(added, removed) do
		table.insert(summary, span)
	end
	local children = {
		ui.row({
			ui.node("text", { key = "summary", spans = summary, grow = 1 }),
			ui.button("Open Git block", { key = "git", icon = "branch", size = "sm", actions = { click = "git" } }),
		}),
	}
	if #cards == 0 then
		table.insert(children, ui.text({ ui.span("No changes since " .. (state.against or ""), "muted") }))
	end
	for _, card in cards do
		table.insert(children, card)
	end
	return { main = ui.col(children) }
end

tern.block.define("diff", {
	init = function(cx, args, saved)
		local state: State = {
			root = args[1] or cx.cwd or "",
			base = if saved then saved.base else args[2] or "",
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
	view = view,
	event = function(state, ev, cx)
		if ev.ev ~= "action" then
			return
		end
		if ev.act == "base" then
			state.base = ev.value or ""
			state.refresh()
		elseif ev.act == "show" then
			state.shown[ev.value] = true
		elseif ev.act == "git" then
			cx:open("base-diff://git/" .. state.root:gsub("[^%w/._~-]", function(c)
				return string.format("%%%02X", c:byte())
			end), { window = ev.window })
		end
	end,
	save = function(state)
		return { base = state.base }
	end,
})
