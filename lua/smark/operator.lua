local buffer = require("smark.buffer")
local list_manipulation = require("smark.list_manipulation")
local cursor = require("smark.cursor")

local M = {}

local pending_block = nil

---@param op { bounds: TextBlockBounds, block: ListItem[], source_lines: string[], li_cursor_coords: LiCursorCoords, to_put_separator_at_start: boolean, to_put_separator_at_end: boolean, ctx: QuoteContext }
function M.set_pending_block(op)
	pending_block = op
end

local function take_pending_block()
	if pending_block == nil then
		return nil
	end

	local pending = pending_block
	pending_block = nil
	return pending.bounds,
		pending.block,
		pending.source_lines,
		pending.li_cursor_coords,
		pending.to_put_separator_at_start,
		pending.to_put_separator_at_end,
		pending.ctx
end

---@param row integer
---@param bounds TextBlockBounds
---@return integer
local function clamp_row_to_block(row, bounds)
	return math.min(math.max(row, bounds.upper), bounds.lower)
end

function M.normal_indent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		take_pending_block()
	assert(bounds ~= nil, "op called outside of list block")

	-- The motion range may reach past the edges of the list block that was
	-- current when the operator was armed (e.g. straddling a blank line);
	-- clip it to the block.
	local start_row = clamp_row_to_block(vim.fn.getpos("'[")[2], bounds)
	local end_row = clamp_row_to_block(vim.fn.getpos("']")[2], bounds)
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	list_manipulation.apply_indent(block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function M.normal_unindent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		take_pending_block()
	assert(bounds ~= nil, "op called outside of list block")

	local start_row = clamp_row_to_block(vim.fn.getpos("'[")[2], bounds)
	local end_row = clamp_row_to_block(vim.fn.getpos("']")[2], bounds)
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	list_manipulation.apply_unindent(block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function M.visual_indent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()
	assert(bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	for _ = 1, vim.v.count1 do
		list_manipulation.apply_indent(block, start_index, end_index)
	end
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function M.visual_unindent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()
	assert(bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	for _ = 1, vim.v.count1 do
		list_manipulation.apply_unindent(block, start_index, end_index)
	end
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function M.visual_toggle_ordered()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()
	assert(bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	list_manipulation.visual_toggle_ordered(block, start_index, end_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function M.visual_toggle_completion()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()
	assert(bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	list_manipulation.visual_toggle_completion(block, start_index, end_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function M.visual_toggle_task()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()
	assert(bounds ~= nil, "op called outside of list block")

	local start_row = vim.fn.getpos("'<")[2]
	local end_row = vim.fn.getpos("'>")[2]
	local start_index = cursor.make_relative_to_containing_li(start_row, block, bounds)
	local end_index = cursor.make_relative_to_containing_li(end_row, block, bounds)

	list_manipulation.visual_toggle_task(block, start_index, end_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

return M
