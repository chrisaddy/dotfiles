args@{
  pkgs,
  lib,
  hasRole,
  ...
}:
let
  # Arch packages that genuinely cannot come from Nix, kept declarative so the
  # set has an owner instead of drifting as hand-run `pacman -S` calls.
  #
  # The bar for adding to this list is "pacman's own dependency graph or the
  # base system needs it". An ordinary CLI tool belongs in home/default.nix
  # instead — Nix wins on PATH, so a pacman copy is only dead weight.
  #
  # Every entry must resolve in the official repos: there is no AUR helper
  # here, so an AUR-only name makes `pacman -S` fail with "target not found"
  # and takes the whole update down with it.
  archSystemPackages = [
    "base"
    "base-devel" # the Arch base toolchain; gcc, m4 and pkgconf hang off it
    "sudo"
    "openssh"
    "less"
    "vim"
    "git"
    "bubblewrap" # glycin (system GTK image loading) links against it
    "alsa-lib" # the prebuilt `leaf` binary links the system libasound.so.2
  ];
  # On NixOS, Home Manager is activated by the system switch, not a
  # standalone user@linux configuration. nix-darwin also passes osConfig.
  platform = if pkgs.stdenv.hostPlatform.isDarwin then "darwin" else "linux";
  switchCommand =
    if pkgs.stdenv.hostPlatform.isLinux && args ? osConfig then
      "nh os switch . -H ${lib.escapeShellArg args.osConfig.networking.hostName}"
    else
      # Back up files like ~/.profile that third-party installers modify.
      ''nh home switch . -b backup -c "$(whoami)@${platform}"'';

  # `upd` and `exevm` used to be a zsh alias and a zsh function. As real
  # scripts on PATH they work from nushell too, without either shell needing to
  # know about the other. A nu `def` calling `zsh -lc upd` cannot work: -lc
  # is non-interactive, so .zshrc (where Home Manager puts aliases and
  # functions) is never read.
  #
  # The binary is `upd`, not `update`, because nushell has an `update` builtin
  # (it edits table cells) and builtins shadow externals — a script named
  # `update` is simply unreachable from the login shell.
  upd = pkgs.writeShellApplication {
    name = "upd";
    # No `nix` here: it would shadow the system Nix that runs the daemon
    # (nixpkgs' 2.35 against a 2.31 daemon). `nh clean` re-executes as root,
    # and root opens the store directly instead of through the daemon, so a
    # newer Nix would work on the same store as the older daemon.
    runtimeInputs = with pkgs; [
      git
      nh
      coreutils
      gnugrep
    ];
    text = ''
      cd "$HOME/dotfiles"

      git pull

      # Arch's system layer is outside Nix's reach, so upgrade it too. Passing
      # the package list to -Syu makes the upgrade and the ensure-installed a
      # single transaction. There is no AUR helper in the loop — everything
      # that used to justify one now comes from Nix.
      if command -v pacman >/dev/null 2>&1; then
        echo "==> Updating Arch system packages"
        sudo pacman -Syu --needed ${lib.concatStringsSep " " archSystemPackages}
      fi

      # All inputs, not just nixpkgs: home-manager, nixvim and nix-darwin all
      # follow nixpkgs, so holding them back pairs old modules with new pkgs.
      nix flake update
      ${switchCommand}
      # The emacs unit is X-RestartIfChanged=false so a switch can never throw
      # away unsaved buffers, which leaves the server on the previous build's
      # config. Move it onto the new build here, but only when the build
      # changed and nothing is unsaved. macOS needs none of this: Home Manager
      # reloads a changed launchd agent itself.
      if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet emacs; then
        wanted=$(systemctl --user show emacs -p ExecStart --value | grep -o '/nix/store/[^ ]*/bin/emacs' || true)
        bin=''${wanted%/emacs}
        # A busy or wedged server must not stall the update; an empty answer
        # counts as "changed" and then fails the unsaved check below.
        running=$(timeout 10 "$bin/emacsclient" -e invocation-directory 2>/dev/null || true)
        if [ -n "$wanted" ] && [ "$running" != "\"$bin/\"" ]; then
          unsaved=$(timeout 10 "$bin/emacsclient" -e \
            '(length (delq nil (mapcar (lambda (b) (and (buffer-file-name b) (buffer-modified-p b))) (buffer-list))))' \
            2>/dev/null || echo unknown)
          if [ "$unsaved" = 0 ]; then
            echo "==> Restarting the Emacs server on the new config"
            systemctl --user restart emacs
          else
            echo "==> Emacs server kept on the old config ($unsaved unsaved buffers)."
            echo "    Save them, then run: systemctl --user restart emacs"
          fi
        fi
      fi
      # Hyprland's config is a plain xdg file, so a running session keeps the
      # old one until told to reload. Find live sessions by their sockets
      # rather than HYPRLAND_INSTANCE_SIGNATURE, which is unset over SSH. A
      # stale socket from a dead session only makes hyprctl fail, harmlessly.
      for sock in "''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/hypr/*/.socket.sock; do
        if ! [ -S "$sock" ] || ! command -v hyprctl >/dev/null 2>&1; then
          continue
        fi
        sig=''${sock%/.socket.sock}
        sig=''${sig##*/}
        echo "==> Reloading Hyprland ($sig)"
        HYPRLAND_INSTANCE_SIGNATURE=$sig timeout 10 hyprctl reload || true
      done
      # The nix-daemon worker of each open `devenv shell` holds a shared lock
      # on /nix/var/nix/gc.lock for the life of the shell. `nix store gc`
      # needs it exclusively and waits with no timeout, so a devenv shell
      # left open in some tab made upd hang here for hours. Prune old
      # generations either way; collect garbage only when no shell blocks it.
      if pgrep -f "devenv shell" >/dev/null; then
        echo "==> Skipping garbage collection: open devenv shells hold the GC lock:"
        pgrep -fl "devenv shell"
        nh clean all --no-gc
      else
        nh clean all
      fi
      git add -A
      # A clean tree is not a failure; skip the commit and still push whatever
      # is already local.
      git diff --cached --quiet || git commit -m 'update'
      git push

      # ~/.claude (skills, memory, CLAUDE.md) is its own repo, synced last so a
      # conflict there cannot block the system update. Commit before pulling:
      # --rebase refuses to run on a dirty tree. Its .gitignore is an allowlist,
      # so `add -A` never picks up sessions or credentials.
      if [ -d "$HOME/.claude/.git" ]; then
        echo "==> Syncing ~/.claude"
        git -C "$HOME/.claude" add -A
        git -C "$HOME/.claude" diff --cached --quiet \
          || git -C "$HOME/.claude" commit -m "update from $(uname -n)"
        git -C "$HOME/.claude" pull --rebase
        git -C "$HOME/.claude" push
      fi
    '';
  };

  work = pkgs.writeShellApplication {
    name = "work";
    runtimeInputs = with pkgs; [
      git
    ];
  };

  # exe.dev VM: create, bootstrap dotfiles on it, connect. Not to be confused
  # with bootstrap.sh, which configures the machine it runs on.
  exevm = pkgs.writeShellApplication {
    name = "exevm";
    runtimeInputs = with pkgs; [
      openssh
      jq
      coreutils
    ];
    text = ''
      vm_name="''${1:-dotfiles-vm}"
      dotfiles_repo="https://github.com/chrisaddy/dotfiles.git"

      echo "Creating VM '$vm_name'..."
      ssh exe.dev new --name="$vm_name"

      echo "Waiting for VM to be ready..."
      while true; do
        vm_status=$(ssh exe.dev ls --json | jq -r ".vms[] | select(.vm_name==\"$vm_name\") | .status")
        if [ "$vm_status" = "running" ]; then
          break
        fi
        echo "  status: $vm_status — waiting..."
        sleep 3
      done
      echo "VM is running!"

      echo "Cloning dotfiles and running bootstrap..."
      # $HOME is escaped so it expands on the VM; $dotfiles_repo is deliberately
      # expanded here, which is what SC2029 warns about.
      # shellcheck disable=SC2029
      ssh "$vm_name.exe.xyz" "git clone $dotfiles_repo \"\$HOME/dotfiles\" && cd \"\$HOME/dotfiles\" && bash bootstrap.sh"

      echo ""
      echo "✅ Setup complete! Connecting to $vm_name..."
      echo ""
      ssh "$vm_name.exe.xyz"
    '';
  };

  # Swagger UI's static bundle, pinned so `swagger` works offline. nixpkgs has
  # no swagger-ui package; the npm dist tarball is the upstream distribution.
  swaggerUiDist = pkgs.fetchzip {
    url = "https://registry.npmjs.org/swagger-ui-dist/-/swagger-ui-dist-5.34.1.tgz";
    hash = "sha256-ABucAF8LlfUaD1SzkeP8e498XpNIFsBvOQyU58IWMEs=";
  };

  # `swagger [spec] [port]`: serve Swagger UI for a local OpenAPI file on
  # localhost. The spec's directory is linked in whole, so relative $refs to
  # sibling files resolve, and edits show up on browser reload.
  swagger = pkgs.writeShellApplication {
    name = "swagger";
    runtimeInputs = with pkgs; [
      python3
      coreutils
    ];
    text = ''
      spec="''${1:-openapi.yaml}"
      port="''${2:-8080}"

      if [ ! -f "$spec" ]; then
        echo "swagger: no such file: $spec" >&2
        echo "usage: swagger [spec=openapi.yaml] [port=8080]" >&2
        exit 1
      fi
      spec_dir=$(realpath "$(dirname "$spec")")
      spec_name=$(basename "$spec")

      root=$(mktemp -d)
      trap 'rm -rf "$root"' EXIT
      for f in ${swaggerUiDist}/*; do
        ln -s "$f" "$root/"
      done
      ln -s "$spec_dir" "$root/spec"
      # Replace the bundled initializer, which points at the petstore demo.
      rm "$root/swagger-initializer.js"
      cat > "$root/swagger-initializer.js" <<EOF
      window.onload = () => {
        window.ui = SwaggerUIBundle({
          url: "spec/$spec_name",
          dom_id: "#swagger-ui",
          deepLinking: true,
          presets: [SwaggerUIBundle.presets.apis, SwaggerUIStandalonePreset],
          layout: "StandaloneLayout",
        });
      };
      EOF

      echo "Swagger UI for $spec at http://localhost:$port"
      python3 -m http.server "$port" --bind 127.0.0.1 --directory "$root"
    '';
  };
in
{
  # exevm and swagger are Chris's (the hyperprior role); upd is for everyone.
  home.packages = [ upd ] ++ lib.optionals (hasRole "hyperprior") [
    exevm
    swagger
  ];
}
