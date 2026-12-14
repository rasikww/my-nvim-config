local M = {}

local ns = vim.api.nvim_create_namespace("nvim.multicursor")
local state = {}

local function reset_state(text, v, c)
	state.text = text
	state.sel_start = { v[2], v[3] }
	state.sel_end = { c[2], c[3] }
	state.start = { v[2], v[3] }
	state.endpos = { c[2], c[3] }
end

local function get_visual()
	local v = vim.fn.getpos("v")
	local c = vim.fn.getpos(".")
	local primary_at_end = c[2] > v[2] or (c[2] == v[2] and c[3] > v[3])
	local start, finish
	if primary_at_end then
		start, finish = v, c
	else
		start, finish = c, v
	end
	local lines = vim.fn.getregion(start, finish, { type = vim.fn.mode() })
	return table.concat(lines, "\n"), start, finish, primary_at_end
end

local function next_start(endpos)
	if endpos[1] == 0 then
		return nil
	end
	local line_len = vim.fn.col({ endpos[1], "$" }) - 1
	if endpos[2] >= line_len then
		if endpos[1] >= vim.api.nvim_buf_line_count(0) then
			return nil
		end
		return { endpos[1] + 1, 0 }
	end
	return { endpos[1], endpos[2] }
end

local function prev_start(startpos)
	if startpos[2] > 1 then
		return { startpos[1], startpos[2] - 2 }
	end
	if startpos[1] <= 1 then
		return nil
	end
	local lnum = startpos[1] - 1
	return { lnum, vim.fn.col({ lnum, "$" }) - 1 }
end

local function find(text, from, backward)
	local pattern = "\\C\\V" .. vim.fn.escape(text, "\\")
	local save = vim.api.nvim_win_get_cursor(0)
	vim.api.nvim_win_set_cursor(0, from)
	local pos = vim.fn.searchpos(pattern, backward and "bW" or "W")
	local endpos = { 0, 0 }
	if pos[1] ~= 0 then
		vim.api.nvim_win_set_cursor(0, { pos[1], pos[2] - 1 })
		endpos = vim.fn.searchpos(pattern, "We")
	end
	vim.api.nvim_win_set_cursor(0, save)
	return pos, endpos
end

local function prepare()
	local text, start, finish, primary_at_end = get_visual()
	if not text or text == "" then
		return nil
	end
	if text:find("\n") then
		vim.notify("Select a single line", vim.log.levels.WARN)
		return nil
	end
	local selection_changed = state.text ~= text
		or state.sel_start[1] ~= start[2]
		or state.sel_start[2] ~= start[3]
		or state.sel_end[1] ~= finish[2]
		or state.sel_end[2] ~= finish[3]
	if selection_changed then
		if primary_at_end then
			vim.cmd("normal! o")
		end
		reset_state(text, start, finish)
	end
	return text
end

local function advance(backward, add)
	local text = prepare()
	if not text then
		return
	end
	local from = backward and prev_start(state.start) or next_start(state.endpos)
	if not from then
		vim.notify(backward and "No previous matches" or "No more matches", vim.log.levels.WARN)
		return
	end
	local pos, endpos = find(text, from, backward)
	if pos[1] == 0 then
		vim.notify(backward and "No previous matches" or "No more matches", vim.log.levels.WARN)
		return
	end
	state.start = { pos[1], pos[2] }
	state.endpos = { endpos[1], endpos[2] }
	-- The primary cursor already covers the selection.
	local is_selection = pos[1] == state.sel_start[1] and pos[2] == state.sel_start[2]
	if add and not is_selection then
		vim.api.nvim_buf_set_extmark(0, ns, pos[1] - 1, pos[2] - 1, {})
	elseif not add then
		vim.hl.range(0, vim.api.nvim_create_namespace("mc-skip"), "Visual", { pos[1] - 1, pos[2] - 1 }, { endpos[1] - 1, endpos[2] }, {
			regtype = "v",
			timeout = 300,
		})
	end
	vim.cmd("nohlsearch")
end

function M.next()
	advance(false, true)
end

function M.next_skip()
	advance(false, false)
end

function M.prev()
	advance(true, true)
end

function M.prev_skip()
	advance(true, false)
end

function M.clear()
	vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
	state = {}
end

return M
