local buffer = require("smark.buffer")
local cursor = require("smark.cursor")
local list_manipulation = require("smark.list_manipulation")

local M = {}

local pending = nil

---Stash the block the operator was armed with, so the operatorfunc acts on the
---block as it was when the operator was chosen rather than as it is now.
---@param list_block ListBlock
function M.set_pending(list_block)
	pending = list_block
end

---@return ListBlock|nil
local function take_pending()
	local list_block = pending
	pending = nil
	return list_block
end

---@param row integer
---@param bounds TextBlockBounds
---@return integer
local function clamp_row_to_block(row, bounds)
	return math.min(math.max(row, bounds.upper), bounds.lower)
end

---The item indices a normal-mode motion covers. The motion can reach past the
---edges of the block the operator was armed with, for example by straddling a
---blank line, so it is clipped to them. The marks are buffer rows while the
---block's bounds are virtual, so each is shifted into the block's row space.
---@param list_block ListBlock
---@return integer start_index
---@return integer end_index
local function pending_motion_range(list_block)
	local bounds = list_block.bounds
	local voffset = list_block.ctx.vupper - 1
	local start_row = clamp_row_to_block(vim.fn.getpos("'[")[2] - voffset, bounds)
	local end_row = clamp_row_to_block(vim.fn.getpos("']")[2] - voffset, bounds)

	local start_index = cursor.make_relative_to_containing_li(start_row, list_block)
	local end_index = cursor.make_relative_to_containing_li(end_row, list_block)
	return start_index, end_index
end

---The item indices a visual selection covers. The marks are buffer rows while
---the block's bounds are virtual, so each is shifted into the block's row space.
---@param list_block ListBlock
---@return integer start_index
---@return integer end_index
local function visual_motion_range(list_block)
	local voffset = list_block.ctx.vupper - 1
	local start_index = cursor.make_relative_to_containing_li(vim.fn.getpos("'<")[2] - voffset, list_block)
	local end_index = cursor.make_relative_to_containing_li(vim.fn.getpos("'>")[2] - voffset, list_block)
	return start_index, end_index
end

---@return ListBlock
local function read_pending()
	local list_block = take_pending()
	assert(list_block ~= nil, "op called outside of list block")
	return list_block
end

function M.normal_indent()
	local list_block = read_pending()
	local start_index, end_index = pending_motion_range(list_block)

	list_manipulation.apply_indent(list_block.block, start_index, end_index, list_block.cursor)
	buffer.write_list_block(list_block)
end

function M.normal_unindent()
	local list_block = read_pending()
	local start_index, end_index = pending_motion_range(list_block)

	list_manipulation.apply_unindent(list_block.block, start_index, end_index, list_block.cursor)
	buffer.write_list_block(list_block)
end

function M.visual_indent()
	local list_block = buffer.read_list_block_at_cursor()
	assert(list_block ~= nil, "op called outside of list block")
	local start_index, end_index = visual_motion_range(list_block)

	for _ = 1, vim.v.count1 do
		list_manipulation.apply_indent(list_block.block, start_index, end_index)
	end

	buffer.write_list_block(list_block)
end

function M.visual_unindent()
	local list_block = buffer.read_list_block_at_cursor()
	assert(list_block ~= nil, "op called outside of list block")
	local start_index, end_index = visual_motion_range(list_block)

	for _ = 1, vim.v.count1 do
		list_manipulation.apply_unindent(list_block.block, start_index, end_index)
	end

	buffer.write_list_block(list_block)
end

function M.visual_toggle_ordered()
	local list_block = buffer.read_list_block_at_cursor()
	assert(list_block ~= nil, "op called outside of list block")
	local start_index, end_index = visual_motion_range(list_block)

	list_manipulation.visual_toggle_ordered(list_block.block, start_index, end_index, list_block.cursor)
	buffer.write_list_block(list_block)
end

function M.visual_toggle_completion()
	local list_block = buffer.read_list_block_at_cursor()
	assert(list_block ~= nil, "op called outside of list block")
	local start_index, end_index = visual_motion_range(list_block)

	list_manipulation.visual_toggle_completion(list_block.block, start_index, end_index, list_block.cursor)
	buffer.write_list_block(list_block)
end

function M.visual_toggle_task()
	local list_block = buffer.read_list_block_at_cursor()
	assert(list_block ~= nil, "op called outside of list block")
	local start_index, end_index = visual_motion_range(list_block)

	list_manipulation.visual_toggle_task(list_block.block, start_index, end_index, list_block.cursor)
	buffer.write_list_block(list_block)
end

return M
