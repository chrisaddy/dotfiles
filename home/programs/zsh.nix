{
  config,
  lib,
  pkgs,
  ...
}:
let
  # These init scripts depend only on the package and its flags, so they
  # are generated at build time instead of running `eval "$(tool init zsh)"`
  # in every new shell.
  initScript =
    name: cmd:
    pkgs.runCommand "${name}-init.zsh" { } ''
      export HOME=$TMPDIR
      ${cmd} > $out
    '';
  starship = config.programs.starship;
  zoxide = config.programs.zoxide;
  atuin = config.programs.atuin;
in
{
  programs.zsh = {
    enable = true;
    dotDir = "${config.xdg.configHome}/zsh";
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    enableCompletion = true;

    # compinit's security check (compaudit) took most of the shell's start
    # time. -C skips it and reuses the dump. The dump's name holds the store
    # paths of the Nix profiles, so a switch that changes the installed
    # completions makes a new dump, and the old ones are deleted then.
    completionInit = ''
      () {
        local key p
        for p in ''${(z)NIX_PROFILES} /etc/profiles/per-user/$USER \
                 $HOME/.local/state/nix/profiles/home-manager; do
          [[ -e $p ]] && key+=''${''${p:A:t}[1,8]}
        done
        local dump=$ZDOTDIR/.zcompdump-$key
        autoload -U compinit
        if [[ -s $dump ]]; then
          compinit -C -d $dump
        else
          rm -f $ZDOTDIR/.zcompdump*(N)
          compinit -d $dump
        fi
      }
    '';

    # starship, zoxide and atuin turn off their own zsh integration; these
    # files replace it, with the same guards and order.
    initContent = lib.mkMerge [
      (lib.mkIf zoxide.enable (
        lib.mkOrder 851 ''
          source ${initScript "zoxide" "${lib.getExe zoxide.package} init zsh ${lib.escapeShellArgs zoxide.options}"}
        ''
      ))
      ''
        export PATH=$HOME/.local/bin:$PATH:$HOME/.cargo

        # Carapace completions. Its script holds $HOME, so it stays a runtime
        # eval (about 3 ms).
        export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
        zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
        source <(carapace _carapace)

        # opam env for the default switch (compiler, dune, ocaml-lsp-server,
        # ocamlformat). Guarded on ~/.opam so a machine that hasn't run
        # `opam init` yet starts a clean shell. --safe keeps opam from rewriting
        # any state just to print the env. Per-project switches still override
        # this via the direnv hook below, which runs at precmd.
        # Skipped inside devenv: an auto-activated devenv shell re-runs this file,
        # and opam would prepend its switch ahead of the project's nix toolchain.
        if [ -z "$DEVENV_ROOT" ] && command -v opam >/dev/null 2>&1 && [ -d "$HOME/.opam" ]; then
          eval "$(opam env --safe)"
        fi

        # devenv native auto-activation (devenv 2.0+). Resolved via $PATH rather
        # than a pinned store path, for the same GC-safety reason as direnv below.
        # Projects opt in with `devenv allow`.
        if command -v devenv >/dev/null 2>&1; then
          eval "$(devenv hook zsh)"
        fi

        # direnv hook resolved via $PATH rather than a pinned store path, so it
        # keeps working after a rebuild + garbage collection deletes the old
        # direnv derivation out from under an already-running shell.
        if command -v direnv >/dev/null 2>&1; then
          _direnv_hook() {
            trap -- ''' SIGINT
            eval "$(direnv export zsh)"
            trap - SIGINT
          }
          typeset -ag precmd_functions
          if (( ! ''${precmd_functions[(I)_direnv_hook]} )); then
            precmd_functions=(_direnv_hook $precmd_functions)
          fi
          typeset -ag chpwd_functions
          if (( ! ''${chpwd_functions[(I)_direnv_hook]} )); then
            chpwd_functions=(_direnv_hook $chpwd_functions)
          fi
        fi

        source $HOME/.secrets

        eval "$(wt config shell init zsh)"
      ''
      (lib.mkIf starship.enable ''
        if [[ $TERM != "dumb" && $TERM != "linux" ]]; then
          source ${initScript "starship" "${lib.getExe starship.package} init zsh --print-full-init"}
        fi
      '')
      (lib.mkIf atuin.enable ''
        if [[ $options[zle] = on ]]; then
          source ${initScript "atuin" "${lib.getExe atuin.package} init zsh ${lib.escapeShellArgs atuin.flags}"}
        fi
      '')
    ];
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    # We install our own $PATH-based hook above; disable HM's, which bakes in an
    # absolute store path that breaks when that store path is GC'd.
    enableZshIntegration = false;
  };
}
