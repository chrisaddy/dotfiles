{ ... }:
# Rex reads one file, init.lua (see `rex config --help`). It is written inline
# like the other programs here. Edit the text below, switch, then
# `rex config reload` (or `rex config check` first to catch Lua errors).
#
# Home-relative .config/rex rather than xdg.configFile: Rex's own default on
# macOS and Linux is ~/.config/rex, and it must not depend on xdg.enable.
#
# leaf (https://github.com/DeepanshuMishraa/leaf) adds its palette actions
# through ./rex-leaf.lua, a copy of upstream lua/leaf/init.lua. Do not use
# `leaf rex install`: it writes these files itself. After a leaf upgrade, copy
# the new upstream file over rex-leaf.lua. The leaf binary is not from Nix; it
# is in ~/.local/bin (or `cargo install leaf-reader`).
{
  home.file.".config/rex/plugins/leaf/init.lua".source = ./rex-leaf.lua;

  home.file.".config/rex/init.lua".text = ''
    dofile(os.getenv("HOME") .. "/.config/rex/plugins/leaf/init.lua").setup({
      bin = { os.getenv("HOME") .. "/.local/bin/leaf" },
    })

    rex.action{
      name  = "then_normal",
      title = "Run an action and return to normal mode",
      args  = { action = "string", args = "object?" },
      run   = function(ctx, args)
        rex.client.queue(args.action, args.args or {})
        rex.client.queue("client.mode.exit_all")
      end,
    }

    -- cmd+h/j/k/l move between panes directly, no mode needed.
    rex.bind("cmd+h", "pane.focus", { direction = "left" })
    rex.bind("cmd+j", "pane.focus", { direction = "down" })
    rex.bind("cmd+k", "pane.focus", { direction = "up" })
    rex.bind("cmd+l", "pane.focus", { direction = "right" })

    -- cmd+[ / cmd+] go to the previous / next tab.
    rex.bind("cmd+[", "client.tab.previous")
    rex.bind("cmd+]", "client.tab.next")

    rex.bind("cmd+d", "pane.close")

    rex.bind("cmd+p", "session.switch")

    rex.bind("cmd+r", "client.mode.enter", { name = "resize" })

    rex.bind("resize/h", "pane.resize", { direction = "left" })
    rex.bind("resize/j", "pane.resize", { direction = "down" })
    rex.bind("resize/k", "pane.resize", { direction = "up" })
    rex.bind("resize/l", "pane.resize", { direction = "right" })
    rex.bind("resize/b", "pane.balance")
  '';
}
