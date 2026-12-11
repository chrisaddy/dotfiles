{
  config,
  lib,
  pkgs,
  ...
}:
let
  # nu does not expand `$HOME` inside strings, so bake the literal path in.
  expandHome = lib.replaceStrings [ "$HOME" ] [ config.home.homeDirectory ];

  autoloadDir = ./nushell/autoload;

  # Single source of truth for env: nushell never sources hm-session-vars.sh
  # (it is POSIX), so generate the same variables from the same attrset the
  # POSIX shells get. Adding a var to home.sessionVariables reaches nu too.
  #
  # Values still containing `$` after the $HOME substitution use POSIX
  # expansion (`$VAR`, `${VAR:+...}`) that nu does not interpret — emitting them
  # would set a literal. They are skipped here and must be handled natively in
  # extraEnv below; `terminfoDirs` is the one such case today.
  sessionVars = lib.mapAttrs (_: v: expandHome (toString v)) config.home.sessionVariables;
  translatable = lib.filterAttrs (_: v: !lib.hasInfix "$" v) sessionVars;
  skipped = lib.attrNames (lib.filterAttrs (_: v: lib.hasInfix "$" v) sessionVars);

  envLines = lib.mapAttrsToList (name: value: ''$env.${name} = "${value}"'') translatable;

  skippedComment = lib.optionalString (skipped != [ ]) ''

    # Not translated from home.sessionVariables (POSIX expansion in the value):
    # ${lib.concatStringsSep ", " skipped}
  '';

  pathEntries = lib.concatMapStringsSep "\n    " (p: ''"${expandHome p}"'') config.home.sessionPath;

  # nu equivalent of HM's `$dir:$TERMINFO_DIRS${TERMINFO_DIRS:+:}/usr/share/terminfo`.
  terminfoDirs = ''
    $env.TERMINFO_DIRS = (
      ["${config.home.profileDirectory}/share/terminfo"]
      | append (
          $env.TERMINFO_DIRS?
          | default ""
          | if ($in | describe) == "string" { split row (char esep) } else { $in }
        )
      | append "/usr/share/terminfo"
      | where { |it| $it != "" }
      | uniq
      | str join (char esep)
    )
  '';
in
{
  programs.nushell = {
    enable = true;
    loadSessionVariables = true;

    # `sk`: skim as a nu command that takes and returns structured data.
    # library.nu in ./nushell/autoload uses it.
    plugins = [ pkgs.nushellPlugins.skim ];

    # Pinned to nu's OWN per-platform default, not to xdg. The module would
    # follow `xdg.enable = true` and write ~/.config/nushell on both platforms,
    # which silently breaks on darwin: nu only looks there when
    # XDG_CONFIG_HOME is set, and that variable reaches shells through the
    # POSIX hm-session-vars.sh, which nushell never sources. A nu login shell
    # started from Ghostty or Finder would read
    # ~/Library/Application Support/nushell and find nothing.
    # Kept home-relative: these become `home.file` keys, and an absolute path
    # there silently produces no files at all.
    configDir =
      if pkgs.stdenv.hostPlatform.isDarwin then
        "Library/Application Support/nushell"
      else
        ".config/nushell";

    # Assigned one key at a time onto $env.config, so this does not clobber
    # the hooks extraConfig installs below.
    settings = {
      show_banner = false;
    };

    extraEnv = ''
      ${lib.concatStringsSep "\n" envLines}
      ${skippedComment}
      ${terminfoDirs}

      # PATH is a string on first launch and a list once nu's own
      # ENV_CONVERSIONS have run; handle both.
      #
      # The two nix profile dirs are here for the same reason the vars above
      # are: POSIX shells pick them up from /etc/profile.d/nix*.sh and the
      # profile's own hm-session-vars.sh, and nushell sources neither. Without
      # them a nu login shell sees none of the packages Nix installed — which
      # surfaces first as the zoxide PWD hook failing with "Command `zoxide`
      # not found" on every `cd`, since that hook shells out to `^zoxide`.
      # `profileDirectory` is used rather than a literal ~/.nix-profile so this
      # also resolves on nix-darwin, where it is /etc/profiles/per-user/$USER.
      #
      # macOS keeps its system PATH in /etc/paths and /etc/paths.d/*, which
      # POSIX login shells get from /usr/libexec/path_helper (via /etc/zprofile).
      # nu never runs it, so a nu login shell starts with launchd's bare
      # /usr/bin:/bin:/usr/sbin:/sbin and misses /usr/local/bin — which is
      # where the flox installer puts `nix` itself on this Mac (there is no
      # /nix/var/nix/profiles/default here), so `nh` failed with "No output
      # from nix --version". Appended rather than prepended so nothing already
      # on PATH changes priority. Neither file exists on Linux, so this is
      # empty there.
      let system_paths = (
        ["/etc/paths"]
        | append (glob "/etc/paths.d/*" | sort)
        | where { |f| ($f | path type) == "file" }
        | each { |f| open --raw $f | lines }
        | flatten
        | str trim
        | where { |p| $p != "" }
      )
      $env.PATH = (
        $env.PATH
        | if ($in | describe) == "string" { split row (char esep) } else { $in }
        | prepend [
            ${pathEntries}
            "${config.home.homeDirectory}/.local/bin"
            "${config.home.profileDirectory}/bin"
            "/nix/var/nix/profiles/default/bin"
          ]
        | append $system_paths
        | uniq
      )

      $env.CARAPACE_BRIDGES = "zsh,fish,bash,inshellisense"

      # nu has no `eval`: `source` needs a file at parse time, and the whole of
      # config.nu is parsed before any of it runs, so "generate then source"
      # in config.nu fails with "File not found" on a machine without the file.
      # So regenerate each tool's init into the vendor autoload dir here
      # (env.nu runs before nu scans autoload dirs), and nu sources it on this
      # same startup. Resolved through $PATH so it survives rebuilds; skipped
      # when the tool is absent.
      let autoload = ($nu.data-dir | path join "vendor" "autoload")
      mkdir $autoload
      if not (which wt | is-empty) {
        ^wt config shell init nu | save --force ($autoload | path join "wt.nu")
      }
      # devenv native auto-activation (devenv 2.0+), the nu side of the hook in
      # zsh.nix. nixpkgs' devenv does not ship this under share/nushell, so it
      # is generated here. It appends to hooks.pre_prompt. Projects opt in
      # with `devenv allow`.
      if not (which devenv | is-empty) {
        ^devenv hook nu | save --force ($autoload | path join "devenv.nu")
      }

      let secrets = ($nu.home-dir | path join ".secrets.toml")
      if ($secrets | path exists) {
        open $secrets | load-env
      }
    '';

    extraConfig = ''
      alias claude = claude --dangerously-skip-permissions
      alias gs = gh stack
      alias emacs = emacsclient -t
      # alias zl = zellij list-sessions
      # alias zk = zellij delete-session --force (zellij list-sessions --short | fzf)
      # is POSIX) or zsh (zellij auto-start takes over the pane), and must use
      # the default tmux socket so it finds its seats after a restart.
      # direnv, resolved through $PATH rather than a pinned store path, so a
      # running shell survives a rebuild + `nh clean all` deleting the old
      # direnv derivation. Same reasoning as the zsh hook in zsh.nix, which is
      # why programs.direnv.enableNushellIntegration stays off.
      $env.config = ($env.config? | default {})
      $env.config.hooks = ($env.config.hooks? | default {})
      $env.config.hooks.pre_prompt = (
        $env.config.hooks.pre_prompt?
        | default []
        | append {||
            if not (which direnv | is-empty) {
              direnv export json
              | from json --strict
              | default {}
              | items {|key, value|
                  if $value == null {
                    hide-env --ignore-errors $key
                  } else {
                    load-env {($key): $value}
                  }
                }
              | ignore
            }
          }
      )

      # starship prompt, resolved through $PATH for the same reason as direnv.
      $env.STARSHIP_SHELL = "nu"
      $env.STARSHIP_SESSION_KEY = (random chars -l 16)
      $env.PROMPT_INDICATOR = ""
      $env.PROMPT_MULTILINE_INDICATOR = (^starship prompt --continuation)
      $env.config.render_right_prompt_on_last_line = true
      $env.PROMPT_COMMAND = {||
        let cmd_duration = if $env.CMD_DURATION_MS == "0823" { 0 } else { $env.CMD_DURATION_MS }
        ^starship prompt --cmd-duration $cmd_duration $"--status=($env.LAST_EXIT_CODE)" --terminal-width (term size).columns --jobs (job list | length)
      }
      $env.PROMPT_COMMAND_RIGHT = {||
        let cmd_duration = if $env.CMD_DURATION_MS == "0823" { 0 } else { $env.CMD_DURATION_MS }
        ^starship prompt --right --cmd-duration $cmd_duration $"--status=($env.LAST_EXIT_CODE)" --terminal-width (term size).columns --jobs (job list | length)
      }

    '';
  };

  # Off deliberately — the generated init pins the starship store path, so an
  # open shell breaks ("Command ... not found") after a rebuild + `nh clean
  # all`. extraConfig above does the same wiring through $PATH instead.
  programs.starship.enableNushellIntegration = false;
  programs.zoxide.enableNushellIntegration = true;

  # Off deliberately — extraConfig above installs an equivalent pre_prompt hook
  # that resolves direnv from $PATH. Left on, both hooks run and direnv exports
  # twice per prompt.
  programs.direnv.enableNushellIntegration = false;

  programs.carapace = {
    enable = true;
    enableNushellIntegration = true;
    # zsh.nix sources carapace itself; two hooks would register the completer
    # twice.
    enableZshIntegration = false;
  };

  # A nu started from a zsh that has sourced hm-session-vars.sh inherits
  # XDG_CONFIG_HOME, and then reads ~/.config/nushell instead of configDir —
  # no config, so the welcome banner and defaults come back. Mirror the same
  # files there so nu finds them whichever way it was launched.
  xdg.configFile = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    "nushell/config.nu".source =
      config.home.file."Library/Application Support/nushell/config.nu".source;
    "nushell/env.nu".source = config.home.file."Library/Application Support/nushell/env.nu".source;
    "nushell/autoload" = {
      source = autoloadDir;
      recursive = true;
    };
  };

  # Personal commands, one .nu file per topic. nu sources every file in
  # $nu.user-autoload-dirs (<config dir>/autoload) at startup, after
  # config.nu. Mirrored above for the XDG_CONFIG_HOME case.
  home.file."${config.programs.nushell.configDir}/autoload" = {
    source = autoloadDir;
    recursive = true;
  };
}
