local new_set = MiniTest.new_set
local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

---A long legal block whose twelfth item ends the ordered list and whose
---thirteenth item is the one under test.
local legal_block = {
	"- This piece of legislation:",
	"  - Provides single clear test for assessing capacity",
	"    ([[2-stage_test_for_capacity]])",
	"  - Checklist for making best interest decisions",
	"  - Allows decision-maker to be assigned to person if they cannot make their",
	"    own decisions",
	"  - Defines deprivation of liberty",
	"  - Provides safeguards ([[Deprivation_of_Liberty_Safeguards]])",
	"- Types of decisions covered:",
	"  - Healthcare",
	"  - Place of residence",
	"  - Financial",
	"- Statutory framework to protect vulnerable people who may not be able to make",
	"  decisions for themselves",
	"- Historical context:",
	"  - The [[MHA]] was created to put safeguards into place for vulnerable people",
	"    with mental health disorders",
	"  - However [[MHA]] does not apply when patients do not have a mental health",
	"    disorder",
	"  - The MCA was created to cover this hole, and comes with legal framework to",
	"    safeguard people in general",
	"  - However as the [[MHA]] is a more powerful legal framework, it should be",
	"    used in preference",
	"- When determination of best interests relates to life-sustaining treatment,",
	"  decision maker must not be motivated by a desire to bring about the patient's",
	"  death",
}

local T = new_set({
	hooks = {
		pre_case = function()
			child.restart({ "-u", "scripts/minimal_init.lua" })
			child.g.mapleader = " "
			child.lua([[
				require('smark').setup()
				_G._set_lines_calls = {}
				local orig = vim.api.nvim_buf_set_lines
				vim.api.nvim_buf_set_lines = function(buf, start, end_, strict, lines)
					table.insert(_G._set_lines_calls, {
						buf = buf,
						start = start,
						end_ = end_,
						strict = strict,
						lines = vim.deepcopy(lines),
					})
					return orig(buf, start, end_, strict, lines)
				end
			]])
			child.bo.filetype = "markdown"
		end,
		post_once = child.stop,
	},
})

local function buffer()
	return child.api.nvim_buf_get_lines(0, 0, -2, true)
end

local function calls()
	return child.lua_get("_G._set_lines_calls")
end

T["write_rules"] = new_set()

---This case deliberately pins the current write strategy rather than just the
---resulting buffer, because the distinction between an inserted row and an
---edited one is easy to break: an insertion has to land before the row that
---follows, not replace the row that precedes. Everything else here asserts only
---behaviour, so the strategy is free to change everywhere else.
T["write_rules"]["inserting a row rewrites only that row"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, legal_block)
	child.api.nvim_win_set_cursor(0, { 15, 0 })
	child.type_keys("A<CR>")

	eq(calls(), {
		{ buf = 0, start = 15, end_ = 15, strict = true, lines = { "  - " } },
	})
end

T["write_rules"]["inserting two rows keeps the block intact"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"- If patient < 5 years, clinical judgement",
		"- Otherwise, try below investigations in order and diagnose if any abnormal:",
		"  1. [[FeNO_test]] (or [[eosinophil]] count for adults):",
		"     - If either are above reference range, diagnose asthma",
		"  2. [[spirometry]]:",
		"     - If obstructive picture with [[bronchodilator]] reversibility, diagnose",
		"       asthma",
		"  3. Twice daily [[PEFR]] diary for 2 weeks:",
		"     - If [[PEFR]] variability amplitude percentage mean > 20%, diagnose asthma",
		"  4. Bronchial challenge testing:",
		"     - In children, try [[eosinophil]] count and [[IgE]] levels first",
		"  5. For children if still inconclusive, refer to paediatric respiratory",
		"     physician",
	})
	child.api.nvim_win_set_cursor(0, { 4, 0 })
	child.type_keys("A<CR>Test<CR>Foobarbaz")

	eq(buffer(), {
		"- If patient < 5 years, clinical judgement",
		"- Otherwise, try below investigations in order and diagnose if any abnormal:",
		"  1. [[FeNO_test]] (or [[eosinophil]] count for adults):",
		"     - If either are above reference range, diagnose asthma",
		"     - Test",
		"     - Foobarbaz",
		"  2. [[spirometry]]:",
		"     - If obstructive picture with [[bronchodilator]] reversibility, diagnose",
		"       asthma",
		"  3. Twice daily [[PEFR]] diary for 2 weeks:",
		"     - If [[PEFR]] variability amplitude percentage mean > 20%, diagnose asthma",
		"  4. Bronchial challenge testing:",
		"     - In children, try [[eosinophil]] count and [[IgE]] levels first",
		"  5. For children if still inconclusive, refer to paediatric respiratory",
		"     physician",
	})
end

T["write_rules"]["outdenting the last list item splits it out of the block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, legal_block)
	child.api.nvim_win_set_cursor(0, { 13, 0 })
	child.type_keys("<lt><lt>")

	eq(buffer(), {
		"- This piece of legislation:",
		"  - Provides single clear test for assessing capacity",
		"    ([[2-stage_test_for_capacity]])",
		"  - Checklist for making best interest decisions",
		"  - Allows decision-maker to be assigned to person if they cannot make their",
		"    own decisions",
		"  - Defines deprivation of liberty",
		"  - Provides safeguards ([[Deprivation_of_Liberty_Safeguards]])",
		"- Types of decisions covered:",
		"  - Healthcare",
		"  - Place of residence",
		"  - Financial",
		"",
		"Statutory framework to protect vulnerable people who may not be able to make",
		"decisions for themselves",
		"",
		"- Historical context:",
		"  - The [[MHA]] was created to put safeguards into place for vulnerable people",
		"    with mental health disorders",
		"  - However [[MHA]] does not apply when patients do not have a mental health",
		"    disorder",
		"  - The MCA was created to cover this hole, and comes with legal framework to",
		"    safeguard people in general",
		"  - However as the [[MHA]] is a more powerful legal framework, it should be",
		"    used in preference",
		"- When determination of best interests relates to life-sustaining treatment,",
		"  decision maker must not be motivated by a desire to bring about the patient's",
		"  death",
	})
end

T["write_rules"]["inserting a separator line keeps the block intact"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"Foobarbaz",
		"- Foo",
		"- Bar",
		"- Baz",
	})
	child.api.nvim_win_set_cursor(0, { 3, 0 })
	child.type_keys("<lt><lt>")

	eq(buffer(), {
		"Foobarbaz",
		"",
		"- Foo",
		"",
		"Bar",
		"",
		"- Baz",
	})
end

---The guarantee the write path exists to provide: rows smark did not change are
---not rewritten. Stated in terms of the outcome rather than the calls, so any
---strategy that satisfies it passes.
---`<leader>lf` is mapped when the FileType autocmd fires, so mapleader has to be
---set in the hook above, before the filetype is assigned.
T["write_rules"]["does not touch the buffer when nothing changed"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "- Foo", "  - Bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	eq(calls(), {})
	eq(buffer(), { "- Foo", "  - Bar" })
end

return T
