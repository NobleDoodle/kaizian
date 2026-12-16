-- B-Suite's palette (colors.toml) over tokyonight, as Kaizian's own theme does: no plugin
-- from outside the theme's own colors, so applying it fetches nothing new.
return {
  {
    "folke/tokyonight.nvim",
    priority = 1000,
    opts = {
      on_colors = function(c)
        c.bg = "#16242d"
        c.bg_dark = "#101b21"
        c.bg_float = "#101b21"
        c.bg_sidebar = "#101b21"
        c.bg_highlight = "#1b2d40"
        c.bg_visual = "#243d56"
        c.fg = "#d6e2ee"
        c.fg_dark = "#d6e2ee"
        c.comment = "#4d86b0"
        c.blue = "#6fb8e3"
        c.cyan = "#b4e4f6"
        c.green = "#5e95bc"
        c.magenta = "#8bc9eb"
        c.purple = "#b1d8ee"
        c.orange = "#8bc9eb"
        c.yellow = "#6fa4c9"
        c.red = "#73a6cb"
        c.border = "#304860"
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
