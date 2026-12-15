# dotfiles

Nix-managed development environment for macOS and Linux, built with Home Manager and nix-darwin via flakes.

Keyboard-centric, Colemak-native, consistently themed with Rose Pine Moon.

## Quick Start

```bash
# Clone
git clone https://github.com/chrisaddy/dotfiles ~/dotfiles
cd ~/dotfiles

# Bootstrap (installs Nix, enables flakes, activates config)
./bootstrap.sh

# Or manually — macOS (Apple Silicon)
nix run home-manager -- switch --flake '.#chrisaddy@darwin'

# Or manually — Linux (x86_64)
nix run home-manager -- switch --flake '.#chrisaddy@linux'

# macOS system config (nix-darwin)
sudo darwin-rebuild switch --flake ~/dotfiles#olympus-3
```

## Structure

```
flake.nix                 # Inputs, system targets, home-manager configs
bootstrap.sh              # Zero-to-configured setup script
darwin/
  default.nix             # nix-darwin system config (macOS)
home/
  default.nix             # Packages, env vars, custom derivations
  packages/               # Vendored lockfiles for npm packages
  programs/
    bat.nix               # Syntax-highlighted cat
    ghostty.nix           # GPU terminal (Linux)
    helix.nix             # Helix editor
    lazygit.nix           # Git TUI
    niri.nix              # Scrollable tiling Wayland compositor (Linux)
    starship.nix          # Shell prompt
    waybar.nix            # Status bar (Linux)
    yazi.nix              # Terminal file manager
    zoxide.nix            # Smart cd
    zsh.nix               # Shell, aliases, functions
```

## Targets

| Config | Platform | Use |
|---|---|---|
| `chrisaddy@darwin` | macOS aarch64 | Primary workstation |
| `chrisaddy@darwin-x86` | macOS x86_64 | Intel Mac |
| `chrisaddy@linux` | Linux x86_64 | Desktop/laptop |
| `chrisaddy@linux-arm` | Linux aarch64 | ARM boards |
| `exedev@linux` | Linux x86_64 | Headless VMs (minimal) |

Headless mode strips graphical programs (Ghostty, Niri, Waybar) and heavy dev tools (codex, cmake, go, rust-analyzer, etc.).

## Design Decisions

### Home-row modifiers (NixOS `thunk`)

Tap to type normally. Hold for 200 ms to use `A` / `;` as Shift, `S` / `L` as Alt,
`D` / `K` as Ctrl, or `F` / `J` as Super. These apply system-wide, including at login.

### EWM (`thunk`)

`Super+h/j/k/l` focuses the pane to the left, below, above, or right. At a
horizontal edge, `h` or `l` enters the nearest side of the adjacent workspace
on the same display. `Super+Shift+l` locks the session.

`Super+d` searches app names case-sensitively (`Fire` matches Firefox, `fire`
doesn't). `Alt+Space t` opens vterm even when a Wayland app has focus.

### Colemak Navigation

Movement keys are remapped throughout to match Colemak home row:

```
m n e i  (Colemak)
h j k l  (QWERTY equivalent)
```

### Theme

Rose Pine Moon everywhere:

- **Neovim** --- rose-pine moon colorscheme
- **Ghostty** --- Rose Pine Moon
- **Lazygit** --- Tokyonight variant
- **Starship** --- Coordinated hex colors
- **Bat** --- TwoDark

### Multiplexer

Zellij is the primary multiplexer.

- `/` split right, `-` split below
- `C-h/j/k/l` navigate panes (no prefix)
- `o` opens sesh session picker via gum
- `Space` choose session

### Neovim

Configured entirely through NixVim. Leader is `Space`.

**Language servers:** basedpyright, ruff, bashls, dockerls, lua_ls, html, markdown_oxide, yamlls

**Formatting on save:** ruff + isort (Python), alejandra (Nix), gofmt, jq, stylua, shfmt, and more via conform.nvim.

**Key workflows:**
- `<leader>ff` find files, `<leader>fg` live grep, `<leader><leader>` buffers
- `<leader>gg` Neogit
- `<leader>o` Oil file browser
- `<leader>u` Undotree
- `gd` go to definition, `K` hover

### Emacs project spaces

`SPC TAB TAB` or `SPC p p` opens a Projectile project in its own Perspective
workspace in the current frame. Switching back restores its splits and live
terminals. `SPC TAB j` / `k` cycles through workspaces. `SPC t` reopens a
workspace's terminal and `SPC T` starts another at the project root. Changing
directory in a shell doesn't move it to another workspace.

`SPC b b`, `C-x b` and `SPC p b` search the current workspace's buffers.
`SPC TAB h` / `l` cycles through them. `SPC b i` lists buffers grouped by
workspace. Press `RET` on a group heading to fold it or on a buffer to
visit it in its workspace. `SPC TAB d` asks before closing the workspace
and killing its unshared buffers.

### Shell

In Emacs, `SPC t` (`M-x vterm`) opens Nushell, or Zsh on headless VMs.

Zsh with starship prompt, carapace completions, direnv, and zoxide.

Notable aliases:
- `vim` -> `nvim`
- `ls` -> `exa -la`
- `lss` -> `yazi`
- `ccc` -> `claude --dangerously-skip-permissions`
- `upd` -> pull, update flake inputs, switch (`nh os switch` on `thunk`, `nh home switch` elsewhere), clean, commit, push
- `exevm()` -> provision exe.dev VMs with dotfiles

## Packages

<details>
<summary>Full package list</summary>

**Core:** cloc, curl, dust, fd, jq, ripgrep, tree, wget

**Dev:** git, claude-code, pi-coding-agent, lazygit, delta, gh, nodejs, sqlite

**Python:** python3, uv, ruff, basedpyright

**Rust:** cargo, rustc, cargo-clean-recursive

**Nix:** nh, devenv, secretspec

**Shell:** starship, zoxide, carapace, bat, eza, gum, just, direnv, sesh

**Terminal:** zellij, yazi

**Darwin-only:** libiconv, clang
**Linux-only:** gcc

**Desktop (non-headless):** codex, fzf, cmake, ninja, go, rust-analyzer, elan, awscli2, google-cloud-sdk, duckdb, ffmpeg
**Linux desktop:** Firefox (default browser)

</details>

## Updating

```bash
# From anywhere
upd

# Or manually — NixOS (includes Home Manager for hyperprior)
nh os switch ~/dotfiles -H thunk

# Or manually — macOS
cd ~/dotfiles
nix run home-manager -- switch --flake '.#chrisaddy@darwin'
```

## License

Do whatever you want with it.
