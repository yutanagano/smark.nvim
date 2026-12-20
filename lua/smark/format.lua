local list_item = require("smark.list_item")

local M = {}

---Shift the cursor past a list item's preamble, to be called after that item's
---marker width has changed. A cursor that was inside the preamble does not move:
---it was sitting on the marker, where the marker's new width is not where the
---user meant to be.
---
---@param li_cursor_coords LiCursorCoords|nil Ignored when nil.
---@param li ListItem
---@param original_preamble_len integer|nil Preamble width before the change
local function repair_preamble(li_cursor_coords, li, original_preamble_len)
	if li_cursor_coords == nil or original_preamble_len == nil then
		return
	end

	if li_cursor_coords.col < original_preamble_len then
		return
	end

	li_cursor_coords.col = li_cursor_coords.col + list_item.get_preamble_length(li) - original_preamble_len
end

---Re-derive the block's first item: keep only the rule it arrived with and
---start its level's numbering at two. Returns the indent width the next item
---is compared against.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param li ListItem
---@param index_counter table<integer, integer>
---@return integer num_spaces
local function fix_first_item(li, index_counter)
	li.indent_rules = { li.indent_rules[#li.indent_rules] }
	li.position_number = 1
	index_counter[1] = 2
	return li.indent_rules[1].num_spaces
end

---Re-derive one item's indent rules and position number from the item before
---it: the item's own indent width decides which levels it shares with its
---predecessor, and the predecessor's rules decide what those levels look like.
---Returns the indent width the next item is compared against.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param li ListItem
---@param prev_li ListItem
---@param prev_original_num_spaces integer|nil The indent width the previous
---item arrived with, or nil when it carried none
---@param index_counter table<integer, integer>
---@return integer|nil num_spaces
local function fix_nested_item(li, prev_li, prev_original_num_spaces, index_counter)
	local li_original_irules = li.indent_rules[#li.indent_rules]
	local top_level_set = false

	li.indent_rules = {}

	if li_original_irules.num_spaces == prev_original_num_spaces then
		li_original_irules.num_spaces = prev_li.indent_rules[#prev_li.indent_rules].num_spaces
	else
		prev_original_num_spaces = li_original_irules.num_spaces
	end

	local prev_nested_ispaces = list_item.get_nested_indent_spaces(prev_li)
	if li_original_irules.num_spaces >= prev_nested_ispaces then
		li.indent_rules[#prev_li.indent_rules + 1] = {
			is_ordered = li_original_irules.is_ordered,
			num_spaces = prev_nested_ispaces,
		}
		li.position_number = 1
		index_counter[#prev_li.indent_rules + 1] = 2
		top_level_set = true
	end

	for ilevel = #prev_li.indent_rules, 1, -1 do
		local is_ordered = prev_li.indent_rules[ilevel].is_ordered
		local num_spaces = prev_li.indent_rules[ilevel].num_spaces

		if li_original_irules.num_spaces >= num_spaces or ilevel == 1 then
			if not top_level_set then
				if is_ordered ~= li_original_irules.is_ordered then
					index_counter[ilevel] = 1
					is_ordered = li_original_irules.is_ordered
				end

				li.position_number = index_counter[ilevel]
				index_counter[ilevel] = index_counter[ilevel] + 1

				top_level_set = true
			end

			li.indent_rules[ilevel] = { is_ordered = is_ordered, num_spaces = num_spaces }
		end
	end

	return prev_original_num_spaces
end

---Mutate array of list items in place to enforce correct indentation and
---numbering. Optionally mutate cursor coordinates in place if supplied. Note
---that this function is called automatically whenever smark reads from the
---current buffer and generates a lua table representation of the list block.
---
---@param block ListItem[]
---@param li_cursor_coords? LiCursorCoords
---@param original_preamble_len? integer The number of characters before
---content on the cursor line at read time. If not supplied, then is computed
---assuming that the list item had no extra whitespace characters before the
---content, which is not necessarily the case at read time.
function M.fix(block, li_cursor_coords, original_preamble_len)
	local index_counter = {}
	local prev_original_num_spaces

	for li_index, li in ipairs(block) do
		if li_cursor_coords ~= nil and li_cursor_coords.list_index == li_index and original_preamble_len == nil then
			original_preamble_len = list_item.get_preamble_length(li)
		end

		if #li.indent_rules == 0 then
			index_counter[1] = 1
			prev_original_num_spaces = nil
		elseif li_index == 1 then
			prev_original_num_spaces = fix_first_item(li, index_counter)
		else
			prev_original_num_spaces = fix_nested_item(li, block[li_index - 1], prev_original_num_spaces, index_counter)
		end

		if li_cursor_coords ~= nil and li_cursor_coords.list_index == li_index then
			if li_cursor_coords.col >= original_preamble_len then
				li_cursor_coords.col = li_cursor_coords.col + list_item.get_preamble_length(li) - original_preamble_len
			elseif li_cursor_coords.col >= list_item.get_preamble_length(li) then
				li_cursor_coords.col = list_item.get_preamble_length(li)
			end
		end
	end
end

---Copy rules `from` and deeper out of `li` into `reference`, which holds the
---specs the items of the range are to be given.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param reference IndentRule[]
---@param li ListItem
---@param from integer Index of the first rule to copy
local function copy_rules_into(reference, li, from)
	for indent_index = from, #li.indent_rules do
		reference[indent_index] = {
			is_ordered = li.indent_rules[indent_index].is_ordered,
			num_spaces = li.indent_rules[indent_index].num_spaces,
		}
	end
end

---Only call this function _after_ fixing indentation, otherwise there will be
---undefined behaviour with respect to cursor position correction.
---
---@param block ListItem[]
---@param li_cursor_coords? LiCursorCoords
function M.fix_numbering(block, li_cursor_coords)
	local index_counter = { 1 }

	for li_index, li in ipairs(block) do
		local current_ilevel = #li.indent_rules

		if current_ilevel == 0 then
			index_counter[1] = 1
		else
			if
				li_index > 1
				and block[li_index - 1].indent_rules[current_ilevel] ~= nil
				and block[li_index - 1].indent_rules[current_ilevel].is_ordered
					~= li.indent_rules[current_ilevel].is_ordered
			then
				index_counter[current_ilevel] = 1
			end

			if index_counter[current_ilevel] == nil then
				index_counter[current_ilevel] = 1
			end

			local prev_preamble_len = list_item.get_preamble_length(li)
			li.position_number = index_counter[current_ilevel]
			repair_preamble(li_cursor_coords, li, prev_preamble_len)

			index_counter[current_ilevel] = index_counter[current_ilevel] + 1
			index_counter[current_ilevel + 1] = 1
		end
	end
end

---Infers what the is_ordered status should be for all the list items within
---the specified range. is_ordered types for as many indent levels as possible
---are first inferred from the list items preceding the range. If the list item
---immediately following the range has further indent levels specified, then
---these further levels are inferred from that. Furthermore, any indent levels
---specified in the item immediately following, that is not specified in the
---item immediately preceding, is overridden to follow the spec in the item
---immediately following.
---
---@param block ListItem[]
---@param start_index integer
---@param end_index integer
---@param li_cursor_coords? LiCursorCoords
function M.propagate_ordered_type(block, start_index, end_index, li_cursor_coords)
	assert(start_index > 1, "ordered type propagation cannot be done for root")

	---@type IndentRule[]
	local reference_indent_rules = {}

	for li_index = start_index - 1, 1, -1 do
		local li = block[li_index]
		if #li.indent_rules > #reference_indent_rules then
			copy_rules_into(reference_indent_rules, li, #reference_indent_rules + 1)
		end
	end

	local preceding_li = block[start_index - 1]
	local lookahead_li = block[end_index + 1]
	if lookahead_li ~= nil and #lookahead_li.indent_rules > #preceding_li.indent_rules then
		copy_rules_into(reference_indent_rules, lookahead_li, #preceding_li.indent_rules + 1)
	end

	for li_index = start_index, end_index do
		local current_li = block[li_index]
		local original_preamble_len = list_item.get_preamble_length(current_li)

		for ilevel_index = 1, #current_li.indent_rules do
			if reference_indent_rules[ilevel_index] ~= nil then
				current_li.indent_rules[ilevel_index].is_ordered = reference_indent_rules[ilevel_index].is_ordered
			end
		end

		repair_preamble(li_cursor_coords, current_li, original_preamble_len)
	end
end

---Modifies block in place to reflect an incremental indent spec update for
---a particular range. The update is done by revising the indent rules of each
---item in the range based on the one directly preceding it. This is useful if
---any edits to part of the list block have caused re-numberings and subsequent
---changes to indentation specs downstream. li_cursor_coords is updated in
---place too if supplied.
---
---`start_index..end_index` is the set of items to *repair*: each takes its
---widths from `block[li_index - 1]`. So `start_index - 1` is read but never
---written, which makes it the reference for the whole pass — it has to already
---be correct, or every item after it inherits the error.
---
---That is what the `+ 1` at most call sites is for. A mutation usually changes
---the item the user acted on, so the repair starts at the item *after* it and
---uses the acted-on item as the reference instead. Leave the `+ 1` off only when
---the boundary item is itself untrustworthy and has to be re-derived from its
---own predecessor.
---
---The asymmetry matters: repairing an item that is already correct is a no-op,
---because it recomputes the widths it already had, whereas skipping one that is
---not is a bug. So the `+ 1` is cheap to add and expensive to remove — with one
---exception, since item 1 has no predecessor it can never be repaired, and the
---range must not start there.
---
---@param block ListItem[]
---@param start_index integer First item to repair. Must be at least 2.
---@param end_index integer Last item to repair
---@param li_cursor_coords? LiCursorCoords
function M.propagate_indent_rules(block, start_index, end_index, li_cursor_coords)
	for li_index = start_index, end_index do
		local current_li = block[li_index]
		local current_ilevel = #current_li.indent_rules

		if current_ilevel > 0 then
			local lookbehind_li = block[li_index - 1]
			local original_preamble_len = list_item.get_preamble_length(current_li)

			for ilevel_index = 1, current_ilevel do
				if lookbehind_li.indent_rules[ilevel_index] ~= nil then
					current_li.indent_rules[ilevel_index].num_spaces =
						lookbehind_li.indent_rules[ilevel_index].num_spaces
				else
					current_li.indent_rules[ilevel_index].num_spaces = list_item.get_nested_indent_spaces(lookbehind_li)
				end
			end

			repair_preamble(li_cursor_coords, current_li, original_preamble_len)
		end
	end
end

---Looks through the tree for any task items with children, and ensures that
---its own completion status reflects that of its children (as a set). For
---example, if a task item is marked as complete but some of its children are
---marked incomplete, then mark the parent item as incomplete. This function
---modifies block in place. Undefined behaviour if called on a block whose
---indent info is not yet fixed.
---
---Walking the block backwards settles every item before the items that contain
---it, because in document order a parent always precedes its children. Leaves
---need no special treatment: with no task descendants to find, they are left as
---they are.
---
---@param block ListItem[]
function M.sanitise_completion_statuses(block)
	for li_index = #block, 1, -1 do
		local li = block[li_index]

		if li.is_task then
			local ilevel = #li.indent_rules
			local task_children_found = false
			local incomplete_child_found = false

			for child_index = li_index + 1, #block do
				local child_li = block[child_index]

				if #child_li.indent_rules <= ilevel then
					break
				end

				if child_li.is_task then
					task_children_found = true
					if not child_li.is_completed then
						incomplete_child_found = true
					end
				end
			end

			if task_children_found then
				li.is_completed = not incomplete_child_found
			end
		end
	end
end

return M
