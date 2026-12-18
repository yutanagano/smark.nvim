local buffer = require("smark.buffer")
local list_manipulation = require("smark.list_manipulation")
local cursor = require("smark.cursor")

local M = {}

local pending_li_block = nil

---@param op { li_block_bounds: TextBlockBounds, li_block: ListItem[], read_time_lines: string[], li_cursor_coords: LiCursorCoords, to_put_separator_at_start: boolean, to_put_separator_at_end: boolean, scope: TextScope }
function M.set_pending_li_block(op)
	pending_li_block = op
end

local function take_pending_li_block()
	if pending_li_block == nil then
		return nil
	end

	local pending = pending_li_block
	pending_li_block = nil
	return pending.li_block_bounds,
		pending.li_block,
		pending.read_time_lines,
		pending.li_cursor_coords,
		pending.to_put_separator_at_start,
		pending.to_put_separator_at_end,
		pending.scope
end

---@param row integer
---@param li_block_bounds TextBlockBounds
---@return integer
local function clamp_row_to_block(row, li_block_bounds)
	return math.min(math.max(row, li_block_bounds.upper), li_block_bounds.lower)
end

function M.normal_indent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		take_pending_li_block()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	-- The motion range may reach past the edges of the list block that was
	-- current when the operator was armed (e.g. straddling a blank line);
	-- clip it to the block.
	local start_row = clamp_row_to_block(vim.fn.getpos("'[")[2], li_block_bounds)
	local end_row = clamp_row_to_block(vim.fn.getpos("']")[2], li_block_bounds)
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	list_manipulation.apply_indent(li_block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function M.normal_unindent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		take_pending_li_block()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	local start_row = clamp_row_to_block(vim.fn.getpos("'[")[2], li_block_bounds)
	local end_row = clamp_row_to_block(vim.fn.getpos("']")[2], li_block_bounds)
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	list_manipulation.apply_unindent(li_block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function M.visual_indent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	for _ = 1, vim.v.count1 do
		list_manipulation.apply_indent(li_block, start_index, end_index)
	end
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function M.visual_unindent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	for _ = 1, vim.v.count1 do
		list_manipulation.apply_unindent(li_block, start_index, end_index)
	end
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function M.visual_toggle_ordered()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	list_manipulation.visual_toggle_ordered_type(li_block, start_index, end_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function M.visual_toggle_completion()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	list_manipulation.visual_toggle_completion(li_block, start_index, end_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function M.visual_toggle_task()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()
	assert(li_block_bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, li_block, li_block_bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, li_block, li_block_bounds)

	list_manipulation.visual_toggle_task(li_block, start_index, end_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

return M
