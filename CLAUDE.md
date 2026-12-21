# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Personal dotfiles repository for Arch Linux and macOS, managed with Nix Home Manager and nix-darwin via flakes.

## Commands

### nix-darwin (macOS system config)
```bash
# Build and activate (requires sudo)
sudo darwin-rebuild switch --flake ~/dotfiles#olympus-3

# Or via nh
sudo nh darwin switch ~/dotfiles
```

### NixOS (`thunk`, ratspace + Hyprland)
```bash
# On thunk, from a clone of this repo
sudo nixos-rebuild switch --flake ~/dotfiles#thunk
```

`hosts/thunk/hardware-configuration.nix` is generated on the machine
(`nixos-generate-config --show-hardware-config`) and must be committed; flakes
ignore untracked files. Home Manager runs as a NixOS module with
all roles, for user `hyperprior`. The login shell stays
zsh so `ssh host "a && b"` works; SSH is key-only and wheel has passwordless
sudo.

`hosts/common/desktops.nix` adds ratspace and Hyprland (through UWSM), and runs
greetd/tuigreet on tty1, which lists every installed Wayland session: F3 picks
one and the greeter remembers it. Any NixOS desktop host can import it;
`desktops.defaultSession` sets the session used before one is remembered
(ratspace, or Hyprland when `desktops.ratspace.enable = false`), and
`desktops.wallpaper` is drawn by swaybg in every session. Pick "Hyprland
(uwsm-managed)", not plain "Hyprland", which never reaches
`graphical-session.target`, so waybar and the wallpaper would not start.
Waybar is one systemd service for all sessions: it starts with
`~/.config/waybar/<session>.json`: hyprland when Hyprland's socket is live,
else ratspace.
Hyprland 0.53+ reads Lua, so `home/programs/hyprland.nix` writes
`hypr/hyprland.lua`; check it with `Hyprland --verify-config -c <file>`.

ratspace (github:orhun/ratspace, the `ratspace` flake input) is not in
nixpkgs: `pkgs/ratspace` builds it with the `tty` feature, and the flake's
`overlays.default` adds it as `pkgs.ratspace` (thunk applies it). The
session runs `ratspace --tty` straight on the VT. Its start script waits for
ratspace's socket and starts `ratspace-session.target`, which brings up
`graphical-session.target` (waybar, with `waybar/ratspace.json`, and the
wallpaper). Its own i3status bar shows while Alt+Shift is held. The build
turns off tap-to-click (libinput 1.33's tap code aborts the compositor;
hyprland.nix turns it off too) and carries `panel-room-and-app-input.patch`: panes are laid out
below a top bar's exclusive zone, clicks reach app windows where they are
drawn (upstream skipped the fit-into-pane transform, so Firefox links missed),
and apps are told they are tiled and focused. The greeter entry runs
`/run/current-system/sw/bin/ratspace-session`, so a switch reaches the next
login without restarting greetd. Upstream reads
its config from a path fixed at build time; `pkgs/ratspace/xdg-config.patch`
changes that to `~/.config/ratspace/ratspace.toml`, which
`home/programs/ratspace.nix` writes from upstream's defaults plus overrides.
`desktops.ratspace.enable = false` removes it.

Screenshots and recordings go through `screencap` (in `desktops.nix`):
`screencap shot [region]` and `screencap rec [region]`, where running `rec`
again stops it. It uses gpu-screen-recorder, which captures through KMS and
so works in ratspace too, where grim and wf-recorder cannot. Recordings run in
the background and a waybar module (signal 9) shows them. Hyprland binds
Alt+Shift+R (Ctrl+Alt+Shift+R for a region), plus Print and Alt+Shift+P for
screenshots. In ratspace, run it from a pane.

The default session is ratspace; Hyprland is one F3 away in the greeter.
tuigreet remembers a session by its path in the session list's store
directory, so a change to the set of sessions forgets the old choice. Emacs is `emacs-pgtk` on this host (every session is Wayland-only)
and runs as Home Manager's `emacs.service`, as everywhere else.
`nixos-rebuild switch` neither starts greetd nor restarts a running
session: reboot, or log out, to pick up changes to it.

### NixOS (`unicorn`, Willa's ThinkPad)
```bash
# From thunk or the Mac: -A forwards your SSH agent, which fetches the
# private willa-dotfiles input. --sudo evaluates as hyperprior (whose agent
# can reach GitHub) and only activates as root.
ssh -A hyperprior@unicorn.tail27c5.ts.net
nixos-rebuild switch --flake ~/dotfiles#unicorn --sudo

# Bring in Willa's latest commits: review, then lock and switch
nix flake update willa-dotfiles
```

Same desktops as thunk (`hosts/common/desktops.nix`), with two users:
`willa` (Home Manager roles dev + desktop + willa, no sudo: her own starter
Emacs and Neovim configs and no AI tools). Her configs live in her own private repo,
`chrisaddy/willa-dotfiles`, a flake exporting `homeModules.default` that
the `willa` role imports; `flake.lock` pins it, so her pushes reach the
laptop only through `nix flake update willa-dotfiles`. Only unicorn passes
`willa-dotfiles` in `extraSpecialArgs`. The other user is `hyperprior` (dev +
hyperprior, wheel, SSH key only; sshd allows no one else). Per-user roles come
from `homeWithRoles` in `flake.nix`, because Home Manager's
`extraSpecialArgs` are shared by all users of a host. `base.nix` sets
`home.username` with `mkDefault`, so the NixOS module's per-user value wins.
`hardware-configuration.nix` is generated on the laptop and committed; until
then evaluation stops at an assertion that names it.

`hosts/unicorn/parental-controls.nix` applies to willa only: pam_time login
hours (on `login`, which greetd includes), a Timekpr-nExT daily allowance
(written by the `timekpr-limits-willa` service from `limits` at the top of
the file), CleanBrowsing Family DNS through resolved with NetworkManager's
DNS ignored, firewall rules that stop her processes reaching any other DNS
server, and Firefox policies: an allowlist of sites (`allowedSites`,
YouTube Kids for now, also the locked start page), and no private windows,
DoH, proxy or add-ons except uBlock Origin. The policies are system-wide, so
hyperprior's Firefox there gets the allowlist too. She can still `nix run`
another browser.

### io hosts (`io1`, `io2`, `io3`, colmena)
```bash
# From the Mac: deploy all io hosts, or only some of them
nix run .#colmena -- apply
nix run .#colmena -- apply --on io2
nix run .#colmena -- apply --on @head
```

CPU-only NixOS servers with 16 GB of RAM each, for local models. The
`colmenaHive` output in `flake.nix` defines them from the `ioHosts` list;
all share `hosts/io/common.nix`, and `hosts/<name>/default.nix` holds the
host's `stateVersion` (and `io.head = true` on io1). colmena connects as
`hyperprior` to `<name>.tail27c5.ts.net` and builds on the target
(`buildOnTarget`), because the Mac cannot build x86_64-linux.

- Each host's `hardware-configuration.nix` is generated on the host and must
  be committed, as for thunk. Without it, evaluation stops with an assertion
  that names the file.
- Ollama (CPU) runs on every host. nginx on io1 (`http://io1/`) sends each
  request to the least busy host, so every host must pull the same models
  (`services.ollama.loadModels`).
- `ggml-rpc-server` (llama.cpp built with `rpcSupport`) runs on every host.
  Setting `io.sharedModel` on io1 to a GGUF path starts `llama-server`, which
  splits that model over all 3 hosts; nginx serves it at `http://io1/shared/`.
  This is the only way to run a model bigger than one host's RAM.
- Ports 11434, 50052 and 80 are open on `tailscale0` only. The RPC server has
  no authentication.

### Home Manager

On the Mac, Home Manager runs as a nix-darwin module, so the nix-darwin
switch above also applies it. Do not run the standalone
`chrisaddy@darwin` switch on that Mac. The module puts the packages in
`/etc/profiles/per-user/chrisaddy`, and the standalone switch puts them in
`~/.nix-profile`; the two remove each other's packages. The first darwin
switch emptied `~/.nix-profile`, and shells that were open then lost their
programs.

The darwin system also runs kanata (`darwin/kanata.nix`): the same
home-row mods as keyd on thunk. The comment at the top of that file gives
the macOS permissions that it needs, one time for each kanata version.

```bash
# Build and activate (a Mac without nix-darwin)
nix run home-manager -- switch --flake '.#chrisaddy@darwin'

# Build and activate (Linux x86_64)
nix run home-manager -- switch --flake '.#chrisaddy@linux'

# Dry-run build (no activation)
nix build '.#homeConfigurations.chrisaddy@darwin.activationPackage' --dry-run
```

## Architecture

### Flake Structure
```
flake.nix              # Flake with home-manager + nix-darwin inputs (+ nixvim, bolt)
bootstrap.sh           # Zero-to-configured setup script
darwin/
  default.nix          # nix-darwin system config (system packages, platform)
  kanata.nix           # Home-row mods (kanata + Karabiner DriverKit driver)
hosts/
  thunk/               # NixOS home server (configuration + hardware-configuration)
  unicorn/             # Willa's ThinkPad (configuration + parental-controls)
  common/desktops.nix  # ratspace + Hyprland + greetd session picker (NixOS desktops)
  io/common.nix        # Shared config of the io model servers (colmena)
  io1/ io2/ io3/       # Per-host stateVersion + hardware-configuration
pkgs/
  ratspace/            # ratspace (not in nixpkgs), exposed by overlays.default
home/
  default.nix          # Entry point: picks the role modules
  roles/               # base, dev, workstation, desktop, hyperprior, willa (see Home Manager roles)
  users/
    hyperprior/        # Chris's emacs.nix and neovim.nix (nixvim); hyperprior role
  programs/
    aerospace.nix      # AeroSpace tiling WM (macOS, gui only; launchd agent)
    bat.nix            # bat config
    foot.nix           # foot terminal (Linux, gui only; transparent background)
    helix.nix          # Helix editor
    hyprland.nix       # Hyprland (NixOS hosts with desktops.nix; Lua config)
    lazygit.nix        # Lazygit TUI
    ratspace.nix       # ratspace config + i3status bar (NixOS hosts with desktops.nix)
    nushell.nix        # Nushell (login shell; workstation role)
    rofi.nix           # rofi theme (Linux, gui only; matches waybar)
    scripts.nix        # `upd`, `exevm`, `swagger` binaries
    starship.nix       # Starship prompt
    tmux.nix           # Tmux (prefix C-a; fzf sessions on prefix+Space, tmux-fzf menu on prefix+F)
    waybar.nix         # Waybar (Linux, gui only)
    yazi.nix           # Yazi file manager
    zellij.nix         # Zellij multiplexer
    zoxide.nix         # Zoxide
    zsh.nix            # Zsh shell
```
)
### Home Manager roles

`home/default.nix` imports `home/roles/base.nix` and one module for each
name in `roles`. `mkHome` in `flake.nix` takes `roles` (default: all), and
the NixOS and nix-darwin hosts pass it in `extraSpecialArgs`.

| Role | Contents | Machines |
|---|---|---|
| `base` (always) | shells, tmux, git, core CLIs, `upd` | all, io hosts only this |
| `dev` | plain Neovim and Emacs, languages, devenv (mise on WSL only); no AI tools | exe.dev VMs and up |
| `workstation` | LSPs and heavy toolchain, nushell, rex, Syncthing | Macs, thunk, WSL |
| `desktop` | Blender, sioyek, Firefox (Linux default browser), WM and bars | Macs, thunk |
| `hyperprior` | Chris's layer: his Emacs and nixvim configs, AI agents (claude-code, omp, rtk, worktrunk, hunk, autolith), cf, secretspec, `exevm`, `swagger`, TV casting | every machine of Chris's except the io hosts |
| `willa` | Willa's own repo (github:chrisaddy/willa-dotfiles, private; the `willa-dotfiles` input): her Emacs (`init.el`) and nixvim configs | willa on unicorn |

- `workstation`, `hyperprior` and `willa` need `dev`, and `hyperprior` and
  `willa` exclude each other (both configure the editors); assertions check
  it. With `dev` and neither, Emacs and Neovim are plain. An unknown role name
  also fails evaluation.
- Without `dev`, `EDITOR` is the system `vim`.
- Anything AI-related goes in `hyperprior`, never `dev`: willa (unicorn)
  has `dev` without `hyperprior`, to learn to program without AI.
- `hasRole` is a module argument for gating details on a role. Use it, not
  the `roles` special argument, which one host's users share (unicorn).
- `gui` (true with `desktop`) is a module argument for details inside a
  module, such as the Dirvish previews in Chris's `emacs.nix`. WSL is the case of
  `workstation` without `desktop`: the full toolchain and no compositor.
- Put a new program or package in the lowest role that needs it. A server
  must stay small.

All program configurations are fully inlined in their .nix files using `xdg.configFile.*.text`.

### Syncthing (`~/notes`)

`home/programs/syncthing.nix` (workstation role) syncs `~/notes` between
the workstations over Tailscale only: no global discovery, relays or NAT
traversal. Each machine keeps its own key outside the repo; the module lists
the public device IDs, and a machine with `id = null` is left out until it
has one. The comment at the top of the file has the steps to add a machine.
Versions of changed and deleted files go to `~/notes/.stversions`. thunk
opens port 22000 (TCP and UDP) on `tailscale0` only.

### OCaml / opam

Nix installs only `opam` and its build prerequisites (`gmp`, `m4`, `pkg-config`,
`unzip`, plus `bubblewrap` on Linux for opam's sandbox). The compiler and all
libraries live in a mutable `~/.opam` outside the Nix store, so first-run setup
is manual:

```bash
# Only on a machine with no ~/.opam yet:
opam init --bare -n
opam switch create default ocaml-base-compiler

# Always — the editor tooling (LSP + formatter):
opam install -y dune ocaml-lsp-server ocamlformat utop
exec zsh   # pick up the opam env
```

`opam switch list` shows whether a switch already exists; `opam switch create`
errors out if the name is taken.

`home/programs/zsh.nix` runs `eval "$(opam env --safe)"` at shell init, guarded on
`~/.opam` existing, so shells work before that bootstrap. The direnv hook runs at
precmd and therefore still overrides this for per-project switches.

`ocaml-lsp-server` and `ocamlformat` must live in the default switch for the
editors to pick them up. Because the toolchain comes from the shell env, start
the editor from a shell; launched from a GUI launcher it will not see the opam
binaries.

OCaml is in the workstation role only, so not on `exedev@linux`.

### Emacs IDE support

`home/users/hyperprior/emacs.nix` sets up lsp-mode, Corfu, Flymake and dape for Rust,
Python, C, Haskell and Bend 2. Language servers come from PATH, not store paths,
so a project's `.envrc` (applied per buffer by `envrc`) can swap in its own
toolchain. Python uses basedpyright and ruff; C uses clangd; Haskell uses
`haskell-language-server-wrapper`, built for the profile's `ghc`. Bend uses
`bolt lsp`, from the `bolt` flake input. The `bend-mode` major mode is
defined inline because no package provides one.

- Emacs 31 skips Flymake backends outside `trusted-content` unless a backend
  is marked `flymake-always-safe`. The config marks lsp-mode's backend safe and
  makes it the only backend in LSP buffers. Without that, LSP buffers show
  no diagnostics.
- The `bolt` wrapper puts its own Bend (2.0.38 or later) first on its PATH.
  Its checker can therefore be newer than the `bend2` that nixpkgs puts in
  the profile.
- Python debugging runs debugpy's adapter from a Nix Python that is not on
  PATH. The program runs under the project's interpreter (`.venv`, `venv`,
  then `python3`), which does not need debugpy installed.

### Emacs file manager

Dirvish replaces Dired everywhere. Its buffers are still `dired-mode`, so
evil-collection's Dired keys apply, with Dirvish's own keys layered on top in
`dirvish-mode-map`. Listings use GNU `ls` from coreutils, because macOS's
BSD `ls` lacks the long options. The preview tools (vips, poppler,
ffmpegthumbnailer, mediainfo, ImageMagick, 7-Zip) and the Nerd Font symbols
are referenced only when `gui` is true, since their output is images.

### Emacs reading and flashcards

- PDFs open in pdf-tools, which needs a graphical frame to draw pages. A
  terminal frame (the `emacs` alias) would show the raw PDF bytes, so a PDF
  opened in one moves to a new graphical frame: always on macOS, and on Linux
  when the daemon has a `DISPLAY`. EPUBs open in nov and work in terminal
  frames too.
- PDF highlights are annotations stored inside the PDF and are kept when you
  save the buffer. EPUB highlights go through org-remark into
  `~/notes/marginalia.org`.
- org-fc is on neither ELPA nor MELPA, so `emacs.nix` builds it from a pinned
  GitHub tag. Its indexer's `find`/`grep`/`xargs`/`gawk`/`sha1sum` calls are
  rewritten to Nix store paths, so neither macOS's BSD tools nor the launchd
  daemon's PATH matter. Cards are `:fc:` headings anywhere under `~/notes`.
- org-roam indexes all of `~/notes` (dailies in `~/notes/daily`). Its
  SQLite database stays in the Emacs directory on each machine and is not
  synced: Syncthing would corrupt it or make conflict copies. Each machine
  builds its own from the synced files. `.stversions` is excluded, because
  its old copies would repeat the notes' IDs.

### Environment
- Editor: nvim (neovim)
- Shell: nushell (login shell) with starship prompt; zsh still installed
- Multiplexer: zellij

### Nushell as login shell

`home/programs/nushell.nix` configures nushell; it is imported whenever
the workstation role is on. `exedev@linux` (dev only) stays on zsh, because both
`bootstrap.sh` and `exevm` drive VMs with `ssh host "a && b"` and nushell has
no `&&`.

Two details that are easy to get wrong:

- `configDir` is pinned to nu's own per-platform default (`Library/Application
  Support/nushell` on darwin, `.config/nushell` on Linux) and is **home
  relative**. It must not follow `xdg.enable`: nu only reads `~/.config/nushell`
  when `XDG_CONFIG_HOME` is set, and that variable only reaches shells via the
  POSIX `hm-session-vars.sh`, which nushell never sources — so a nu shell
  started from Ghostty or Finder would find no config. An *absolute* path here
  silently generates no config files at all.
- Env vars are generated from `home.sessionVariables` / `home.sessionPath`, so
  adding one there reaches nu too. Values containing POSIX expansion (`$VAR`,
  `${VAR:+...}`) are skipped, since nu does not interpret them, and must be
  written natively in `extraEnv` — `TERMINFO_DIRS` is the current example.

Changing the login shell is manual and one-time (nix-darwin only writes
`/etc/shells`). `chsh` records a literal path, so use the profile path, never a
store path — a store path becomes a dead login shell after `nh clean all`:

```bash
# macOS, after `darwin-rebuild switch`
chsh -s /etc/profiles/per-user/chrisaddy/bin/nu

# Linux: bootstrap.sh does this (also appends to /etc/shells)
chsh -s ~/.nix-profile/bin/nu
```

Verify with `dscl . -read /Users/chrisaddy UserShell` (macOS) or
`getent passwd "$USER"` (Linux), then open a **new** terminal while keeping the
current one alive. Rollback is `chsh -s /bin/zsh`.

`upd` and `exevm` are real binaries from `home/programs/scripts.nix` rather
than zsh aliases/functions, so both shells get them. A nu wrapper calling
`zsh -lc upd` would not work: `-lc` is non-interactive, so `.zshrc` — where
Home Manager puts aliases and functions — is never read.

### The `upd` script

`home/programs/scripts.nix` builds `upd` with `writeShellApplication`, which
means shellcheck runs at build time — a shell mistake fails `nix build`, not the
next run.

It is named `upd` rather than `update` because nushell ships an `update`
builtin (it edits table cells) and builtins shadow externals, so from the
login shell a binary called `update` can never be invoked.

On a pacman machine it also upgrades the system layer, which Nix does not own:

```sh
sudo pacman -Syu --needed <archSystemPackages>
```

Passing the package list to `-Syu` makes the upgrade and the ensure-installed
one transaction. Detection is `command -v pacman`, which works because
`writeShellApplication` appends `:$PATH` after the Nix runtime inputs, so
`/usr/bin` is still on PATH.

There is **no AUR helper** in the loop. Every entry in `archSystemPackages`
must therefore resolve in the official repos — an AUR-only name makes
`pacman -S` exit with "target not found", and `set -o errexit` takes the whole
update down with it before any Nix work runs.

`archSystemPackages` is the declarative list of things that genuinely cannot
come from Nix: the Arch base (`base`, `base-devel`, `sudo`, `openssh`, `less`),
`bubblewrap` because `glycin` links against it, and `vim`/`git` as the rescue
floor — a broken Nix profile takes `nvim` and Nix's `git` with it, and repairing
the flake needs an editor and a way to reach the repo. **An ordinary CLI tool
does not belong there**; put it in `home/default.nix`. Nix wins on PATH, so a
pacman copy of a tool Nix already provides is dead weight.
