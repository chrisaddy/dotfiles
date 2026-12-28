{
  config,
  lib,
  pkgs,
  nixvim,
  hasRole,
  ...
}:
let
  # sioyek highlights, on the machines that have sioyek (the desktop role,
  # home/programs/sioyek.nix). The plugin reads sioyek's databases at
  # ~/.local/share/sioyek, so the build points it at the shared.db in
  # ~/notes and at sioyek's local.db for this platform.
  sioyek = hasRole "desktop";
  sioyekSharedDb = "${config.home.homeDirectory}/notes/sioyek/shared.db";
  sioyekLocalDb =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/sioyek/local.db"
    else
      "${config.home.homeDirectory}/.local/share/sioyek/local.db";
  # The jump script uses PyMuPDF, when it can import it, for the exact
  # place on the page. Without it, sioyek opens the PDF and searches for the
  # text. PyMuPDF needs mupdf's Python bindings, and they do not build in
  # this nixpkgs (the wrapper generator fails on fz_pixmap).
  sioyekPython = pkgs.python3;
  sioyekHighlights = pkgs.vimUtils.buildVimPlugin {
    pname = "nvim-sioyek-highlights";
    version = "0-unstable-ed275e3";
    src = pkgs.fetchFromGitHub {
      owner = "jbuck95";
      repo = "nvim-sioyek-highlights";
      rev = "ed275e3766d9055503b4ad1aebb9fde75e81b80a";
      hash = "sha256-RRVUG6OMjhQy2mw8LjFUSkoZd2u1FzdJlbZiXq/vwMU=";
    };
    postPatch = ''
      substituteInPlace scripts/jump_to_highlight.py \
        --replace-fail 'Path.home() / ".local/share/sioyek/local.db"' 'Path("${sioyekLocalDb}")' \
        --replace-fail 'Path.home() / ".local/share/sioyek/shared.db"' 'Path("${sioyekSharedDb}")' \
        --replace-fail '"sioyek",' '"${pkgs.sioyek}/bin/sioyek",'
      substituteInPlace lua/sioyek-highlights/init.lua \
        --replace-fail '{"python3", script_path' '{"${sioyekPython}/bin/python3", script_path'
      substituteInPlace lua/sioyek-highlights/config.lua lua/sioyek-highlights/health.lua \
        --replace-fail '~/.local/share/sioyek/shared.db' '${sioyekSharedDb}'
    '';
    dependencies = [ pkgs.vimPlugins.telescope-nvim ];
  };

  nixvimPkg = nixvim.legacyPackages.${pkgs.stdenv.hostPlatform.system}.makeNixvim {
    viAlias = true;
    vimAlias = true;

    # flake.nix makes nixvim's nixpkgs `follows` ours, so nixvim's own pin no
    # longer matches. Pointing `nixpkgs.source` at the nixpkgs we actually
    # build against silences its mismatch warning.
    nixpkgs.source = pkgs.path;

    # `makeNixvim` defaults this to false, which makes the wrapper pass a ~600
    # char multi-line `--cmd "lua ..."` argument to hide XDG/system config dirs
    # at startup. Zellij's session resurrection records that argv verbatim and
    # renders it as the pane frame title, which then overflows the frame. There
    # is no `~/.config/nvim` here, so keeping the XDG dirs in the runtimepath
    # costs nothing and keeps the command line to a single store path.
    impureRtp = true;

    globals.mapleader = " ";

    # <leader>sh inserts a sioyek highlight, <leader>sj opens the PDF at
    # the highlight under the cursor. The plugin runs the sqlite3 CLI.
    extraPlugins = lib.optional sioyek sioyekHighlights;
    extraPackages = lib.optional sioyek pkgs.sqlite;
    extraConfigLua = lib.optionalString sioyek ''
      require("sioyek-highlights").setup({})
    '';

    # claudecode.nvim's nixvim module enables this, which both drags an unfree
    # nixpkgs claude-code into the closure and puts its pinned version on nvim's
    # PATH ahead of the self-updating CLI in ~/.local/bin. `terminal_cmd` names
    # that CLI directly, so the packaged one is redundant.
    dependencies.claude-code.enable = false;

    # Startup took 270 ms, a third of it loading obsidian, octo, fzf-lua and
    # fidget before they were used. They now load on first use (lazyLoad
    # below, through lz-n); lzn-auto-require also loads one when other code
    # `require`s it. vim.loader caches compiled Lua between starts, and the
    # config and plugins are byte-compiled at build time.
    luaLoader.enable = true;
    performance.byteCompileLua = {
      enable = true;
      plugins = true;
    };

    clipboard = {
      register = "unnamedplus";
    };

    opts = {
      number = true;
      relativenumber = true;
      shiftwidth = 2;
      expandtab = true;
      ignorecase = true;
      smartcase = true;
    };

    # Errors show inline, in the sign column, and in a float on hover, worst
    # first. clangd's clang-tidy checks arrive through the same channel.
    diagnostic.settings = {
      severity_sort = true;
      virtual_text.source = "if_many";
      float.source = true;
      underline = true;
    };

    # nvim has no built-in detection for Bend.
    filetype.extension.bend = "bend";

    # `:make` parses compiler output with 'errorformat', whose default already
    # understands gcc/clang. Open the quickfix list only when there is
    # something in it; `]q`/`[q` (nvim built-ins) walk it.
    autoCmd = [
      {
        event = "QuickFixCmdPost";
        pattern = "[^l]*";
        command = "cwindow";
      }
      # obsidian.nvim's UI (checkboxes, hidden link syntax) needs conceal,
      # and warns at startup when 'conceallevel' is 0. Set it for markdown
      # only; a global value would also hide characters in other file types,
      # such as the quotes in JSON.
      {
        event = "FileType";
        pattern = "markdown";
        command = "setlocal conceallevel=2";
      }
      # gopls formats with gofmt, which does not add or remove imports. Run
      # its organizeImports code action before the write, synchronously, so
      # the saved file has the final import block. This autocmd is defined
      # at startup, before lsp-format adds its own BufWritePre on LspAttach,
      # so the imports change first and the format runs on the result.
      {
        event = "BufWritePre";
        pattern = "*.go";
        callback.__raw = ''
          function(args)
            local client = vim.lsp.get_clients({ bufnr = args.buf, name = "gopls" })[1]
            if not client then return end
            local params = vim.lsp.util.make_range_params(0, client.offset_encoding)
            params.context = { only = { "source.organizeImports" }, diagnostics = {} }
            local res = client:request_sync("textDocument/codeAction", params, 1000, args.buf)
            for _, action in ipairs((res and res.result) or {}) do
              if action.edit then
                vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
              end
            end
          end
        '';
      }
    ];

    # nvim sets 'background' from the terminal's light/dark report, and
    # tokyonight picks `light_style` or `style` to follow.
    colorschemes.tokyonight = {
      enable = true;
      settings = {
        style = "night";
        light_style = "day";
        # Let the terminal's background (the WezTerm wallpaper) show through.
        transparent = true;
        styles = {
          sidebars = "transparent";
          floats = "transparent";
        };
      };
    };

    keymaps = [
      {
        mode = "n";
        key = "<leader>cc";
        action = "<CMD>ClaudeCode<CR>";
        options.desc = "toggle [c]laude";
      }
      {
        mode = "n";
        key = "<leader>cf";
        action = "<CMD>ClaudeCodeFocus<CR>";
        options.desc = "[f]ocus claude";
      }
      {
        mode = "n";
        key = "<leader>cb";
        action = "<CMD>ClaudeCodeAdd %<CR>";
        options.desc = "add [b]uffer to context";
      }
      # Visual-mode send is the point of the WebSocket bridge: the selection
      # arrives as an @-mention rather than pasted text.
      {
        mode = "v";
        key = "<leader>cs";
        action = "<CMD>ClaudeCodeSend<CR>";
        options.desc = "[s]end selection to claude";
      }
      {
        mode = "n";
        key = "<leader>cy";
        action = "<CMD>ClaudeCodeDiffAccept<CR>";
        options.desc = "accept diff ([y]es)";
      }
      {
        mode = "n";
        key = "<leader>cn";
        action = "<CMD>ClaudeCodeDiffDeny<CR>";
        options.desc = "deny diff ([n]o)";
      }
      # nvim 0.11+ already maps grn/gra/grr/gri/K/[d/]d; these fill the gaps.
      {
        mode = "n";
        key = "gd";
        action.__raw = "vim.lsp.buf.definition";
        options.desc = "goto [d]efinition";
      }
      {
        mode = "n";
        key = "<leader>e";
        action.__raw = "vim.diagnostic.open_float";
        options.desc = "show [e]rror";
      }
      {
        mode = "n";
        key = "<leader>m";
        action = "<CMD>make<CR>";
        options.desc = "[m]ake (errors to quickfix)";
      }
      {
        mode = "n";
        key = "<leader>o";
        action = "<CMD>Oil<CR>";
        options.desc = "[o]pen parent directory";
      }
      {
        mode = "n";
        key = "<leader>fdb";
        action = "<CMD>FzfLua diagnostics_document<CR>";
        options.desc = "[b]uffer";
      }
      {
        mode = "n";
        key = "<leader>fdq";
        action = "<CMD>FzfLua quickfix<CR>";
        options.desc = "[q]uickfix";
      }
      {
        mode = "n";
        key = "<leader>fdw";
        action = "<CMD>FzfLua diagnostics_workspace<CR>";
        options.desc = "[w]orkspace";
      }
      {
        mode = "n";
        key = "<leader>ff";
        action = "<CMD>FzfLua files<CR>";
        options.desc = "[f]iles";
      }
      {
        mode = "n";
        key = "<leader>fs";
        action = "<CMD>FzfLua live_grep<CR>";
        options.desc = "[s]earch";
      }
      {
        mode = "n";
        key = "<leader>fm";
        action = "<CMD>FzfLua marks<CR>";
        options.desc = "[m]arks";
      }
      {
        mode = "n";
        key = "<leader>fM";
        action = "<CMD>FzfLua<CR>";
        options.desc = "[M]enu";
      }
      {
        mode = "n";
        key = "<leader>fr<CR>";
        action = "<CMD>FzfLua registers";
        options.desc = "[r]egisters";
      }
      {
        mode = "n";
        key = "<leader>gb";
        action = "<CMD>FzfLua git_branches<CR>";
        options.desc = "[b]ranches";
      }
      {
        mode = "n";
        key = "<leader>gB";
        action = "<CMD>FzfLua git_blame<CR>";
        options.desc = "[B]lame";
      }
      {
        mode = "n";
        key = "<leader>gc";
        action = "<CMD>FzfLua git_commits";
        options.desc = "[c]ommits";
      }
      {
        mode = "n";
        key = "<leader>gd";
        action = "<CMD>CodeDiff<CR>";
        options.desc = "[d]iff";
      }
      {
        mode = "n";
        key = "<leader>gg";
        action = "<CMD>LazyGit<CR>";
        options.desc = "Lazy [g]it";
      }
      {
        mode = "n";
        key = "<leader>gh";
        action = "<CMD>FzfLua git_hunks<CR>";
        options.desc = "[h]unks";
      }
      {
        mode = "n";
        key = "<leader>gs";
        action = "<CMD>FzfLua git_status<CR>";
        options.desc = "[s]tatus";
      }
      {
        mode = "n";
        key = "<leader>gw";
        action = "<CMD>FzfLua git_worktrees<CR>";
        options.desc = "[w]orktrees";
      }
      # harpoon2 exposes `list` and `ui` as objects with colon-methods, so these
      # have to be raw lua closures — there is no `:Harpoon` command, and a
      # dot-call like `harpoon.ui.toggle_quick_menu()` passes no `self`.
      {
        mode = "n";
        key = "<leader>ha";
        action.__raw = ''function() require("harpoon"):list():add() end'';
        options.desc = "[a]dd file";
      }
      {
        mode = "n";
        key = "<leader>hh";
        action.__raw = ''
          function()
            local harpoon = require("harpoon")
            harpoon.ui:toggle_quick_menu(harpoon:list())
          end
        '';
        options.desc = "toggle quick menu";
      }
      {
        mode = "n";
        key = "<leader>hn";
        action.__raw = ''function() require("harpoon"):list():next() end'';
        options.desc = "[n]ext mark";
      }
      {
        mode = "n";
        key = "<leader>hp";
        action.__raw = ''function() require("harpoon"):list():prev() end'';
        options.desc = "[p]revious mark";
      }
      {
        mode = "n";
        key = "<leader>h1";
        action.__raw = ''function() require("harpoon"):list():select(1) end'';
        options.desc = "mark 1";
      }
      {
        mode = "n";
        key = "<leader>h2";
        action.__raw = ''function() require("harpoon"):list():select(2) end'';
        options.desc = "mark 2";
      }
      {
        mode = "n";
        key = "<leader>h3";
        action.__raw = ''function() require("harpoon"):list():select(3) end'';
        options.desc = "mark 3";
      }
      {
        mode = "n";
        key = "<leader>h4";
        action.__raw = ''function() require("harpoon"):list():select(4) end'';
        options.desc = "mark 4";
      }
      {
        mode = "n";
        key = "<leader>u";
        action = "<CMD>FzfLua undotree<CR>";
        options.desc = "[u]ndotree";
      }
      {
        mode = "n";
        key = "<leader>w";
        action = "<CMD>w<CR>";
        options.desc = "[w]rite File";
      }
    ];

    plugins = {
      aerial = {
        enable = true;
        settings = {
          attach_mode = "global";
          backends = [
            "treesitter"
            "lsp"
            "markdown"
          ];
        };
      };
      bacon.enable = true;
      blink-cmp = {
        enable = true;
        settings = {
          keymap = {
            preset = "default";
            "<Tab>" = [ "fallback" ];
            "<C-l>" = [
              "snippet_forward"
              "fallback"
            ];
          };
          sources = {
            default = [
              "lsp"
              "path"
              "buffer"
              "avante"
            ];
            providers = {
              avante = {
                module = "blink-cmp-avante";
                name = "Avante";
              };
            };
          };
        };
      };
      blink-cmp-avante.enable = true;
      blink-pairs.enable = true;
      # Talks to the Claude Code CLI over a WebSocket, so the Max subscription is
      # used through Anthropic's own client rather than by presenting Claude
      # Code's OAuth client_id from another program.
      claudecode = {
        enable = true;
        settings = {
          # `dependencies.claude-code` is disabled above, so nothing puts a
          # packaged CLI on nvim's PATH; name the self-updating one in
          # ~/.local/bin directly.
          terminal_cmd = "${config.home.homeDirectory}/.local/bin/claude";
        };
      };
      codediff.enable = true;
      floaterm = {
        enable = true;
        settings = {
          height = 0.9;
          width = 0.9;
          keymap_kill = "<leader>tk";
          keymap_new = "<leader>tn";
        };
      };
      fidget = {
        enable = true;
        lazyLoad.settings.event = "LspAttach";
      };
      # flash.enable = true;
      fzf-lua = {
        enable = true;
        lazyLoad.settings.cmd = "FzfLua";
      };
      gitsigns.enable = true;
      harpoon.enable = true;
      lualine.enable = true;
      neogit.enable = true;
      lz-n.enable = true;
      lzn-auto-require.enable = true;
      obsidian = {
        enable = true;
        lazyLoad.settings = {
          ft = "markdown";
          cmd = "Obsidian";
        };
        settings = {
          # Only the new `:Obsidian <subcommand>` form. With the default
          # (true), obsidian.nvim 3.x shows a deprecation warning at startup.
          legacy_commands = false;
          # The title is the note ID and file name (`My Note.md`), like the
          # Obsidian app and the existing notes, instead of the default
          # zettel ID (`1765123456-ABCD.md`). `/` would make a subdirectory,
          # so it becomes `-`. With no title, use the date and time.
          note_id_func.__raw = ''
            function(title)
              if title ~= nil and vim.trim(title) ~= "" then
                return (vim.trim(title):gsub("/", "-"))
              end
              return os.date("%Y-%m-%d %H%M%S")
            end
          '';
          workspaces = [
            {
              name = "notes";
              path = "~/notes";
            }
          ];
        };
      };
      octo = {
        enable = true;
        lazyLoad.settings.cmd = "Octo";
      };
      oil.enable = true;
      lazygit = {
        enable = true;
        settings = {
          floating_window_scaling_factor = 1.0;
        };
      };
      lsp = {
        enable = true;
        servers = {
          basedpyright.enable = true;
          bashls.enable = true;
          # Reads compile_commands.json (e.g. `bear -- make`, or CMake's
          # CMAKE_EXPORT_COMPILE_COMMANDS) for flags and include paths.
          clangd = {
            enable = true;
            cmd = [
              "clangd"
              "--background-index"
              "--clang-tidy"
              "--header-insertion=never"
            ];
          };
          docker_compose_language_service.enable = true;
          dockerls.enable = true;
          # The wrapper and ghc come from the workstation profile: the
          # wrapper picks the HLS build for the project's GHC.
          # lsp-format formats on save through HLS, with fourmolu.
          hls = {
            enable = true;
            package = null;
            installGhc = false;
            settings.haskell.formattingProvider = "fourmolu";
          };
          # Needs `go` on PATH at runtime; it comes from the user profile, not
          # from this module. lsp-format formats Go on save through it (gofmt).
          helm_ls.enable = true;
          html.enable = true;
          just.enable = true;
          markdown_oxide.enable = true;
          nixd.enable = true;
          nushell.enable = true;
          postgres_lsp.enable = true;
          racket_langserver = {
            enable = true;
            package = null;
          };
          ruff.enable = true;
          rust_analyzer = {
            enable = true;
            installRustc = true;
            installCargo = true;
          };
          sqls.enable = true;
          sqruff.enable = true;
          ty.enable = true;
          yamlls.enable = true;
        };
      };
      lsp-format.enable = true;
      web-devicons.enable = true;
      snacks.enable = true;
      treesitter = {
        enable = true;
        grammarPackages = with pkgs.vimPlugins.nvim-treesitter.builtGrammars; [
          bash
          c
          haskell
          json
          lua
          make
          markdown
          markdown_inline
          nix
          python
          racket
          rust
          toml
          yaml
        ];
      };
      which-key = {
        enable = true;
        settings.spec = [
          {
            __unkeyed-1 = "<leader>a";
            group = "[a]vante";
          }
          {
            __unkeyed-1 = "<leader>c";
            group = "[c]laude";
          }
          {
            __unkeyed-1 = "<leader>f";
            group = "[f]ind";
          }
          {
            __unkeyed-1 = "<leader>fd";
            group = "[d]iagnostics";
          }
          {
            __unkeyed-1 = "<leader>g";
            group = "[g]it";
          }
          {
            __unkeyed-1 = "<leader>h";
            group = "[h]arpoon";
          }
          {
            __unkeyed-1 = "<leader>s";
            group = "[s]ioyek";
          }
          {
            __unkeyed-1 = "<leader>t";
            group = "[t]erminal";
          }
        ];
      };
    };
  };

in
{
  home.packages = [ nixvimPkg ];
}
