return {
	{
		"bjarneo/hackerman.nvim",
		dependencies = { "NobleDoodle/aether.nvim" }, -- Ensure aether is loaded first
		priority = 1000,
	},
	{
		"LazyVim/LazyVim",
		opts = {
			colorscheme = "hackerman",
		},
	},
}
