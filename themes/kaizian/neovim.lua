return {
	{
		"folke/tokyonight.nvim",
		priority = 1000,
		opts = {
			on_colors = function(c)
				c.bg = "#150a1a"
				c.bg_dark = "#100714"
				c.bg_float = "#100714"
				c.bg_sidebar = "#100714"
				c.magenta = "#fa49e1"
				c.purple = "#9d7bec"
				c.cyan = "#62c5fc"
				c.orange = "#fc9f42"
				c.fg = "#d9cee8"
			end,
		},
	},
	{
		"LazyVim/LazyVim",
		opts = {
			colorscheme = "tokyonight-night",
		},
	},
}
