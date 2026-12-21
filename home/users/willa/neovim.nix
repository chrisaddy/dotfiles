# Willa's Neovim (the willa role), configured with nixvim: the settings are
# written in Nix below and turned into Neovim's Lua config at build time.
# It starts with built-in features only, for her to grow.
#
# Every line that starts with # is a comment. After a change here, a rebuild
# (ask Dad) puts the new `nvim` on your PATH.
#
# Ways to learn more:
#   :Tutor          inside Neovim, the tutorial (start here!)
#   :help number    what an option below does (any option name works)
#   https://nix-community.github.io/nixvim   every nixvim setting and plugin
{
  pkgs,
  nixvim,
  ...
}:
let
  nvim = nixvim.legacyPackages.${pkgs.stdenv.hostPlatform.system}.makeNixvim {
    # `vi` and `vim` open Neovim too.
    viAlias = true;
    vimAlias = true;

    # The space bar starts your own shortcuts (see `keymaps` below).
    globals.mapleader = " ";

    # Options: each one is `:set <name>` in Neovim. See `:help <name>`.
    opts = {
      # Line numbers.
      number = true;
      # Use the mouse to click, select and scroll.
      mouse = "a";
      # Spaces, not tab characters, and 4 of them per indent.
      expandtab = true;
      tabstop = 4;
      shiftwidth = 4;
      # Search ignores upper/lower case, unless you type a capital letter.
      ignorecase = true;
      smartcase = true;
      # Copy and paste share the system clipboard (Ctrl+C / Ctrl+V elsewhere).
      clipboard = "unnamedplus";
      # Keep 5 lines visible above and below the cursor.
      scrolloff = 5;
      # Undo still works after closing and reopening a file.
      undofile = true;
    };

    # A color scheme that comes with Neovim. `:colorscheme <Tab>` lists the
    # others; try one, then put its name here.
    colorscheme = "habamax";

    # Your own shortcuts. "<leader>" is the space bar (set above), so the
    # first one is: press Space, then w.
    keymaps = [
      {
        mode = "n";
        key = "<leader>w";
        action = "<cmd>write<cr>";
        options.desc = "Save the file";
      }
      {
        mode = "n";
        key = "<leader>q";
        action = "<cmd>quit<cr>";
        options.desc = "Close the window";
      }
    ];

    # Plugins go here, for example:
    #   plugins.which-key.enable = true;   # shows the keys you can press next
    #   plugins.telescope.enable = true;   # find files and text
  };
in
{
  home.packages = [ nvim ];
}
