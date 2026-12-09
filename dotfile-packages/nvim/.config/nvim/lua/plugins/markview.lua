-- For `plugins/markview.lua` users.
return {
	"OXY2DEV/markview.nvim",
	lazy = false,

	-- Completion for `blink.cmp`
	dependencies = { "saghen/blink.cmp" },
	opts = {
		preview = {
			max_buf_lines = 5000, -- Default is often small; increase for larger files
			draw_range = { 200, 200 }, -- Lines above and below the cursor to render
		},
	},
}
