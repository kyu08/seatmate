-- Helper for scripts/mux/herdr.sh. herdr answers in JSON, and nvim is the one JSON parser seatmate-nv can count on.
--
--   nvim --clean -l herdr.lua list-panes <tab id>
--       one "<pane id> <pid> <pane number> <command>" line per pane in the tab
--   nvim --clean -l herdr.lua show-numbers <tab id> <pane id to skip> <seconds>
--       label each other pane in the tab with its number, then restore the labels

local function herdr(...)
	local r = vim.system({ "herdr", ... }, { text = true }):wait()
	if r.code ~= 0 then
		error(r.stderr ~= "" and r.stderr or r.stdout, 0)
	end
	return vim.json.decode(r.stdout, { luanil = { object = true, array = true } }).result
end

-- Pane ids look like w1:p2. herdr has no per-tab pane index, so the number after "p" stands in for one.
local function number(pane_id)
	return pane_id:match(":p(%d+)$") or pane_id
end

local function panes_in(tab)
	local found = {}
	for _, p in ipairs(herdr("pane", "list").panes) do
		if p.tab_id == tab then
			table.insert(found, p)
		end
	end
	return found
end

local cmd, tab = arg[1], arg[2]

local function main()
	if cmd == "list-panes" then
		for _, p in ipairs(panes_in(tab)) do
			local info = herdr("pane", "process-info", "--pane", p.pane_id).process_info
			local fg = (info.foreground_processes or {})[1]
			-- seatmate-nv searches the descendants of this pid for nvim
			local pid = info.shell_pid or (fg and fg.pid)
			if pid then
				-- print() writes to stderr under `nvim -l`
				io.stdout:write(("%s %d %s %s\n"):format(p.pane_id, pid, number(p.pane_id), fg and fg.name or "-"))
			end
		end
	elseif cmd == "show-numbers" then
		local skip, seconds = arg[3], tonumber(arg[4]) or 5
		local saved = {}
		for _, p in ipairs(panes_in(tab)) do
			if p.pane_id ~= skip then
				saved[p.pane_id] = p.label or false
				herdr("pane", "rename", p.pane_id, "seatmate: pane " .. number(p.pane_id))
			end
		end
		vim.uv.sleep(seconds * 1000)
		for id, label in pairs(saved) do
			if label then
				pcall(herdr, "pane", "rename", id, label)
			else
				pcall(herdr, "pane", "rename", id, "--clear")
			end
		end
	else
		error("herdr.lua: unknown command " .. tostring(cmd), 0)
	end
end

local ok, err = pcall(main)
if not ok then
	io.stderr:write((tostring(err):gsub("\n?$", "\n")))
	os.exit(1)
end
