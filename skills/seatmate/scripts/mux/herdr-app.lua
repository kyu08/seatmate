-- Helper for scripts/mux/herdr-app.sh. `hc` answers in JSON, and nvim is the one JSON parser seatmate-nv can count on.
--
--   nvim --clean -l herdr-app.lua list-panes <tab id>
--       one "<terminal> <pid> <terminal> <command>" line per live terminal in the tab

local function hc(...)
	local r = vim.system({ "hc", ... }, { text = true }):wait()
	if r.code ~= 0 then
		error(r.stderr ~= "" and r.stderr or r.stdout, 0)
	end
	return vim.json.decode(r.stdout, { luanil = { object = true, array = true } })
end

local function main()
	local cmd, tab = arg[1], arg[2]
	if cmd ~= "list-panes" then
		error("herdr-app.lua: unknown command " .. tostring(cmd), 0)
	end
	-- herdr-app puts the id of the tab a terminal is shown in into the label herdr.tab
	for _, t in ipairs(hc("ls", "--json", "--label", "herdr.tab=" .. tab).terminals or {}) do
		local info = hc("get", "--json", t.address)
		-- seatmate-nv searches the descendants of this pid for nvim
		local pid = info.pid or (info.foreground and info.foreground.pid)
		if pid then
			local name = (info.foreground and info.foreground.name or "-"):gsub("%s", "_")
			-- print() writes to stderr under `nvim -l`. herdr-app has no pane numbers, so the address stands in for one
			io.stdout:write(("%s %d %s %s\n"):format(t.address, pid, t.address, name))
		end
	end
end

local ok, err = pcall(main)
if not ok then
	io.stderr:write((tostring(err):gsub("\n?$", "\n")))
	os.exit(1)
end
