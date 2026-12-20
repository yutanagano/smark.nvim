local list_item = require("smark.list_item")
local format = require("smark.format")

local M = {}

---The contiguous run of items that are at least as deeply indented as the item
---at `index`; `index` itself is always in it. Only a *shallower* item ends the
---run, so any immediately deeper items come along too.
---
---Declared ahead of its callers because Lua resolves it as an upvalue.
---@param block ListItem[]
---@param index integer
---@return integer start
---@return integer stop
local function not_shallower_range(block, index)
	local ilevel = #block[index].indent_rules
	local start = index
	local stop = index

	while start > 1 and #block[start - 1].indent_rules >= ilevel do
		start = start - 1
	end
	while stop < #block and #block[stop + 1].indent_rules >= ilevel do
		stop = stop + 1
	end

	return start, stop
end

---The contiguous run of items strictly deeper than `ilevel`, starting just after
---`after_index`. Empty when the item there has nothing below it.
---@param block ListItem[]
---@param after_index integer
---@param ilevel integer
---@return integer start
---@return integer stop
local function deeper_range(block, after_index, ilevel)
	local stop = after_index

	while stop < #block and #block[stop + 1].indent_rules > ilevel do
		stop = stop + 1
	end

	return after_index + 1, stop
end

---Insert `new_li` below the cursor's item and step the cursor onto it.
---
---Declared ahead of its callers because Lua resolves it as an upvalue.
---@param block ListItem[]
---@param li_cursor_coords LiCursorCoords
---@param new_li ListItem
local function insert_item_below(block, li_cursor_coords, new_li)
	table.insert(block, li_cursor_coords.list_index + 1, new_li)
	li_cursor_coords.list_index = li_cursor_coords.list_index + 1
	li_cursor_coords.content_lnum = 1
end

---Edit block, ispec_array and li_cursor_coords in place to reflect the
---entry of <CR> in insert mode at the specified cursor coordinates. Only call
---this function after fixing format.
---
---@param block ListItem[]
---@param li_cursor_coords LiCursorCoords
---@return boolean new_line_at_cursor True if new line has been generated at
---cursor position
function M.apply_insert_newline(block, li_cursor_coords)
	local current_li = block[li_cursor_coords.list_index]

	if list_item.content_is_empty(current_li) then
		M.apply_unindent(block, li_cursor_coords.list_index, li_cursor_coords.list_index, li_cursor_coords)
		return false
	end

	local content_before, content_after = list_item.split_content_at_cursor(current_li, li_cursor_coords)
	current_li.content = content_before

	local new_li = list_item.get_empty_like(current_li)
	new_li.content = content_after

	insert_item_below(block, li_cursor_coords, new_li)

	if li_cursor_coords.col == 0 then
		current_li.indent_rules = {}
	else
		li_cursor_coords.col = list_item.get_preamble_length(new_li)
	end

	format.fix_numbering(block, li_cursor_coords)
	-- No `+ 1`: the new item is the boundary case. `get_empty_like` copied the
	-- widths of `current_li`, but a few lines up that item may have had its
	-- `indent_rules` emptied, so the copy is no longer trustworthy.
	format.propagate_indent_rules(block, li_cursor_coords.list_index, #block, li_cursor_coords)
	format.sanitise_completion_statuses(block)

	if list_item.content_ends_in_colon(current_li) and list_item.content_is_empty(new_li) then
		M.apply_indent(block, li_cursor_coords.list_index, li_cursor_coords.list_index, li_cursor_coords)
	end

	return true
end

---Edit block and li_cursor_coords in place to reflect the entry of "o" in
---normal mode at the specified relative cursor coordinates.
---
---@param block ListItem[]
---@param li_cursor_coords LiCursorCoords
function M.apply_normal_o(block, li_cursor_coords)
	local current_li = block[li_cursor_coords.list_index]

	if li_cursor_coords.list_index == #block and list_item.content_is_empty(current_li) then
		local new_li = list_item.get_empty_like(current_li)
		new_li.indent_rules = {}
		table.insert(block, new_li)
		li_cursor_coords.list_index = li_cursor_coords.list_index + 1
		li_cursor_coords.content_lnum = 1
		li_cursor_coords.col = 0
		return
	end

	local new_li = list_item.get_empty_like(current_li)
	insert_item_below(block, li_cursor_coords, new_li)

	li_cursor_coords.col = list_item.get_preamble_length(new_li)

	format.fix_numbering(block, li_cursor_coords)
	-- `+ 1`: unlike `apply_insert_newline`, nothing here disturbs the item above,
	-- so the new item is a sound reference for everything after it.
	format.propagate_indent_rules(block, li_cursor_coords.list_index + 1, #block, li_cursor_coords)
	format.sanitise_completion_statuses(block)

	if list_item.content_ends_in_colon(current_li) then
		M.apply_indent(block, li_cursor_coords.list_index, li_cursor_coords.list_index, li_cursor_coords)
	end
end

---Edit block and li_cursor_coords (if supplied) in place to reflect
---indenting one level the list items from start_index to end_index inclusive.
---If the first item to be indented has no siblings above it, it will result in
---a no-op. The one exception to this is the root (first row) of a list block,
---where the entire block will be indented. Only call this function after first
---fixing format. Ensure that start_index and end_index are within bounds of
---the list block, otherwise this can cause undefined behaviour.
---
---@param block ListItem[]
---@param start_index integer index of first list item to indent
---@param end_index integer index of last list item to indent
---@param li_cursor_coords? LiCursorCoords
function M.apply_indent(block, start_index, end_index, li_cursor_coords)
	if start_index == 1 then
		for li_index = 1, #block do
			local current_li = block[li_index]
			local original_preamble_len = list_item.get_preamble_length(current_li)

			for _, irule in ipairs(current_li.indent_rules) do
				irule.num_spaces = irule.num_spaces + 2
			end

			if
				li_cursor_coords ~= nil
				and li_cursor_coords.list_index == li_index
				and li_cursor_coords.col >= original_preamble_len
			then
				li_cursor_coords.col = li_cursor_coords.col + 2
			end
		end
		return
	end

	for li_index = start_index, end_index do
		if li_index == start_index and #block[li_index].indent_rules > #block[li_index - 1].indent_rules then
			return
		end

		table.insert(block[li_index].indent_rules, {
			is_ordered = block[li_index].indent_rules[#block[li_index].indent_rules].is_ordered, -- to be inferred later
			num_spaces = block[li_index].indent_rules[#block[li_index].indent_rules].num_spaces, -- to be inferred later
		})
	end

	format.propagate_ordered_type(block, start_index, end_index, li_cursor_coords)
	format.fix_numbering(block, li_cursor_coords)
	-- No `+ 1`: the entry appended to each selected item copies the previous
	-- deepest width, which is a placeholder rather than an inferred value.
	format.propagate_indent_rules(block, start_index, #block, li_cursor_coords)
	format.sanitise_completion_statuses(block)
end

---Edit block and li_cursor_coords (if supplied) in place to reflect
---unindenting one level the list items from start_index to end_index
---inclusive. Only call this function after first fixing format. Ensure that
---start_index and end_index are within bounds of the list block, otherwise
---this can cause undefined behaviour.
---
---Special case: if the root list item is already indented (there are a
---positive number of spaces preceding the first bullet), and the selection to
---unindent contains a bullet at the root level, then the whole list block is
---unindented.
---
---@param block ListItem[]
---@param start_index integer 1-indexed number of first line to unindent
---@param end_index integer 1-indexed number of last line to unindent
---@param li_cursor_coords? LiCursorCoords
function M.apply_unindent(block, start_index, end_index, li_cursor_coords)
	local root_num_spaces = block[1].indent_rules[#block[1].indent_rules].num_spaces

	if root_num_spaces > 0 then
		local min_ilevel_in_selection
		for li_index = start_index, end_index do
			local current_ispaces = block[li_index].indent_rules[#block[li_index].indent_rules].num_spaces
			if min_ilevel_in_selection == nil or current_ispaces < min_ilevel_in_selection then
				min_ilevel_in_selection = current_ispaces
			end
		end

		if min_ilevel_in_selection == root_num_spaces then
			local deindent_amount = math.min(2, root_num_spaces)
			for li_index = 1, #block do
				local current_li = block[li_index]
				for _, irule in ipairs(current_li.indent_rules) do
					irule.num_spaces = irule.num_spaces - deindent_amount
				end
			end
			return
		end
	end

	local original_end_index_ilevel = #block[end_index].indent_rules
	-- Items below the selection are unindented too, but only while they stay
	-- strictly deeper than the last selected item, so that the whole block never
	-- loses its final indent level.
	local deeper_start, deeper_stop = deeper_range(block, end_index, math.max(1, original_end_index_ilevel))

	for li_index = start_index, end_index do
		table.remove(block[li_index].indent_rules)
	end

	for li_index = deeper_start, deeper_stop do
		table.remove(block[li_index].indent_rules)
	end

	format.fix_numbering(block, li_cursor_coords)
	-- `+ 1`: unindenting drops the deepest entry and leaves the widths of the
	-- ones that remain untouched, so the first item de-indented is still sound.
	format.propagate_indent_rules(block, start_index + 1, #block, li_cursor_coords)
	format.sanitise_completion_statuses(block)
end

---For a given region within a list block, toggle whether the list element type
---is ordered or unordered. This edits block in place to reflect the
---changes. The ordered type is toggled for the list element which the cursor
---is on, as well as all its contiguous siblings (list elements that are at the
---same indent level, and that are all children of the same parent list
---element). Only call this function after first fixing format.
---
---@param block ListItem[]
---@param li_cursor_coords LiCursorCoords
function M.normal_toggle_ordered(block, li_cursor_coords)
	local cursor_li = block[li_cursor_coords.list_index]
	local cursor_ilevel = #cursor_li.indent_rules
	local target_ordered = not cursor_li.indent_rules[cursor_ilevel].is_ordered
	local start_index, stop_index = not_shallower_range(block, li_cursor_coords.list_index)

	for li_index = start_index, stop_index do
		block[li_index].indent_rules[cursor_ilevel].is_ordered = target_ordered
	end

	format.fix_numbering(block)
	-- `+ 1`: toggling rewrites `is_ordered` only, never `num_spaces`, so the first
	-- item of the group keeps the widths it already had and serves as reference.
	format.propagate_indent_rules(block, start_index + 1, stop_index)
end

---For a given region within a list block, toggle whether the list element type
---is ordered or unordered. This edits block in place to reflect the
---changes. The ordered type is toggled for the list elements between
---start_index and end_index. The type is toggled to the opposite type from
---that of the list element that is under the cursor. Only call this function
---after first fixing format. Ensure that start_index and end_index are within
---bounds.
---
---@param block ListItem[]
---@param start_index integer 1-indexed number of first line of selection
---@param end_index integer 1-indexed number of last line of selection
---@param li_cursor_coords LiCursorCoords
function M.visual_toggle_ordered(block, start_index, end_index, li_cursor_coords)
	local cursor_li = block[li_cursor_coords.list_index]
	local target_ordered_status = not cursor_li.indent_rules[#cursor_li.indent_rules].is_ordered

	for li_index = start_index, end_index do
		local current_li = block[li_index]
		local current_ilevel = #current_li.indent_rules

		current_li.indent_rules[current_ilevel].is_ordered = target_ordered_status

		local child_start, child_stop = deeper_range(block, li_index, current_ilevel)
		for child_index = child_start, child_stop do
			block[child_index].indent_rules[current_ilevel].is_ordered = target_ordered_status
		end
	end

	format.fix_numbering(block)
	-- `+ 1`: as in `normal_toggle_ordered`, only `is_ordered` changes here.
	format.propagate_indent_rules(block, start_index + 1, #block)
end

---For a given task list element, toggle wether the task is completed or not.
---This edits block in place to reflect the changes. The completion of the
---task list element that the cursor is on will be toggled. If the current list
---element also has any children that are also task list elements, they will
---also all be toggled to the same comletion status as well. Only call this
---function after first fixing format.
---
---@param block ListItem[]
---@param li_cursor_coords LiCursorCoords
function M.normal_toggle_completion(block, li_cursor_coords)
	local cursor_li = block[li_cursor_coords.list_index]
	local cursor_ilevel = #cursor_li.indent_rules
	local target_completion_status = not cursor_li.is_completed

	if not cursor_li.is_task then
		return
	end

	cursor_li.is_completed = target_completion_status

	local child_start, child_stop = deeper_range(block, li_cursor_coords.list_index, cursor_ilevel)
	for li_index = child_start, child_stop do
		local child_li = block[li_index]

		if child_li.is_task then
			child_li.is_completed = target_completion_status
		end
	end

	format.sanitise_completion_statuses(block)
end

---For a given region within a list block containing task list elements, toggle
---whether they are marked as completed. This edits block in place to
---reflect the changes. The completion status is toggled for the list elements
---between start_index and end_index. For any list elements in the range that
---are not of a task type, this results in a no-op. The completion status is
---toggled to the opposite type from that of the list element that is under the
---cursor. Only call this function after first fixing format. Ensure that
---start_index and end_index are within bounds.
---
---@param block ListItem[]
---@param start_index integer 1-indexed index of the first selected list item
---@param end_index integer 1-indexed index of the last selected list item
---@param li_cursor_coords LiCursorCoords
function M.visual_toggle_completion(block, start_index, end_index, li_cursor_coords)
	local cursor_li = block[li_cursor_coords.list_index]
	local target_completion_status = not cursor_li.is_completed
	local current_parent_task_li = nil

	for li_index = start_index, end_index do
		local current_li = block[li_index]
		if current_li.is_task then
			current_li.is_completed = target_completion_status
			if current_parent_task_li == nil or #current_li.indent_rules <= #current_parent_task_li.indent_rules then
				current_parent_task_li = current_li
			end
		end
	end

	if current_parent_task_li ~= nil then
		local child_start, child_stop = deeper_range(block, end_index, #current_parent_task_li.indent_rules)
		for li_index = child_start, child_stop do
			local child_li = block[li_index]

			if child_li.is_task then
				child_li.is_completed = target_completion_status
			end
		end
	end

	format.sanitise_completion_statuses(block)
end

---For a given region within a list block, toggle whether the list element is a
---task element. This edits block in place to reflect the changes. Whether a
---list item is a task is toggled for the list element which the cursor is on,
---as well as all its contiguous siblings (list elements that are at the same
---indent level, and that are all children of the same parent list element).
---Only call this function after first fixing format.
---
---@param block ListItem[]
---@param li_cursor_coords LiCursorCoords
function M.normal_toggle_task(block, li_cursor_coords)
	local cursor_li = block[li_cursor_coords.list_index]
	local cursor_ilevel = #cursor_li.indent_rules
	local target_is_task_status = not cursor_li.is_task
	local start_index, stop_index = not_shallower_range(block, li_cursor_coords.list_index)

	for li_index = start_index, stop_index do
		if #block[li_index].indent_rules == cursor_ilevel then
			block[li_index].is_task = target_is_task_status
		end
	end

	format.sanitise_completion_statuses(block)
end

---For a given region within a list block, toggle whether they are task list
---elements. This edits block in place to reflect the changes. The ordered
---type is toggled for the list elements between start_index and end_index. If
---the list elemen under the cursor when calling this method is already a task
---list item, then the selection is all toggled to become non-task list
---elements, and vice versa. Only call this function after first fixing format.
---Ensure that start_index and end_index are within bounds.
---
---@param block ListItem[]
---@param start_index integer 1-indexed index of the first selected list item
---@param end_index integer 1-indexed index of the last selected list item
---@param li_cursor_coords LiCursorCoords
function M.visual_toggle_task(block, start_index, end_index, li_cursor_coords)
	local cursor_li = block[li_cursor_coords.list_index]
	local target_is_task_status = not cursor_li.is_task

	for li_index = start_index, end_index do
		local current_li = block[li_index]
		current_li.is_task = target_is_task_status
	end

	format.sanitise_completion_statuses(block)
end

return M
