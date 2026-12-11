-- Helper for scripts/mux/herdr-app.sh. `hc` answers in JSON, and nvim is the one JSON parser seatmate-nv can count on.
--
--   nvim --clean -l herdr-app.lua list-panes <tab id>
--       one "<terminal> <pid> <terminal> <command>" line per live terminal in the tab
--   nvim --clean -l herdr-app.lua pane <terminal>
--       the same line for one terminal, whichever tab it is in
--   nvim --clean -l herdr-app.lua active-tab
--       "<tab id> <space name> / <tab name>" for the tab the user is looking at (the active tab of the active space)

local function run(cmd)
	local ok, r = pcall(function()
		return vim.system(cmd, { text = true }):wait()
	end)
	if not ok then
		-- vim.system raises when the command is not installed
		error(("%s: %s"):format(cmd[1], r), 0)
	end
	if r.code ~= 0 then
		error(r.stderr ~= "" and r.stderr or r.stdout, 0)
	end
	return vim.json.decode(r.stdout, { luanil = { object = true, array = true } })
end

local function hc(...)
	return run({ "hc", ... })
end

-- Prints the line seatmate-nv reads for a pane. Returns false when the terminal has no process to search.
local function print_pane(address)
	local info = hc("get", "--json", address)
	-- seatmate-nv searches the descendants of this pid for nvim
	local pid = info.pid or (info.foreground and info.foreground.pid)
	if not pid then
		return false
	end
	local name = (info.foreground and info.foreground.name or "-"):gsub("%s", "_")
	-- print() writes to stderr under `nvim -l`. herdr-app has no pane numbers, so the address stands in for one
	io.stdout:write(("%s %d %s %s\n"):format(address, pid, address, name))
	return true
end

local function find_active(list)
	for _, item in ipairs(list or {}) do
		if item.active then
			return item
		end
	end
end

local commands = {}

function commands.list_panes(tab)
	-- herdr-app puts the id of the tab a terminal is shown in into the label herdr.tab
	for _, t in ipairs(hc("ls", "--json", "--label", "herdr.tab=" .. tab).terminals or {}) do
		print_pane(t.address)
	end
end

function commands.pane(address)
	local info = hc("get", "--json", address)
	if info.state ~= "live" then
		error(("terminal %s is not running"):format(address), 0)
	end
	if not print_pane(address) then
		error(("terminal %s has no process"):format(address), 0)
	end
end

-- `hc` knows terminals only. Which space and tab are active is known to the app, so ask its CLI.
function commands.active_tab()
	local space = find_active(run({ "herdr-app", "ls" }).spaces)
	local tab = space and find_active(space.tabs)
	if not tab then
		error("herdr-app ls shows no active tab", 0)
	end
	io.stdout:write(("%s %s / %s\n"):format(tab.id, space.name or "-", tab.name or "-"))
end

local function main()
	local fn = commands[(tostring(arg[1])):gsub("-", "_")]
	if not fn then
		error("herdr-app.lua: unknown command " .. tostring(arg[1]), 0)
	end
	fn(arg[2])
end

local ok, err = pcall(main)
if not ok then
	io.stderr:write((tostring(err):gsub("\n?$", "\n")))
	os.exit(1)
end
