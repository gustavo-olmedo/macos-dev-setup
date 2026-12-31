# macOS development setup

Set up a Zsh development terminal on Apple Silicon. The Bash entry point runs an ordered list of independent modules. Only the terminal module is enabled.

## Requirements

- A Homebrew-supported macOS release on an Apple Silicon Mac. Run a native terminal session (`uname -m` should print `arm64`).
- Internet access and a regular user account. Homebrew may request administrator authorization during its initial installation.
- Git and GitHub SSH access for the clone below. If Git is unavailable, run `xcode-select --install` first or download and extract the GitHub source archive.

## Install

```bash
git clone git@github.com:gustavo-olmedo/macos-dev-setup.git
cd macos-dev-setup
chmod +x install.sh
./install.sh
```

Run without sudo. If Apple prompts for Command Line Tools, complete the installation and rerun `./install.sh`. The module accepts an active Xcode toolchain and uses the [official Homebrew installer](https://brew.sh/) when needed.

### Finish in iTerm2

1. Open **iTerm2 → Settings → Profiles**, select the active profile and open **Text**.
2. Choose **MesloLGS NF** under **Font**. If a separate non-ASCII font is enabled, choose the same family there.
3. Open a new login session. The installer uses macOS Zsh when available and leaves your login shell unchanged. Run `exec zsh -l` if needed.
4. Follow the [Powerlevel10k](https://github.com/romkatv/powerlevel10k) wizard or run `p10k configure`. The wizard can rewrite prompt settings. Save a separate copy of any existing `~/.p10k.zsh` before using it.

## What gets installed

| Components | Purpose |
| --- | --- |
| Apple Command Line Tools, Homebrew | Compiler toolchain and package management |
| Zsh, Oh My Zsh, Powerlevel10k | Interactive shell, plugins and prompt |
| iTerm2, MesloLGS NF | Terminal emulator and prompt glyphs |
| git, lazygit | Version control and interactive Git interface |
| curl, wget | HTTP requests and downloads |
| jq, yq | Query JSON and YAML |
| tree, eza, bat | Browse directories and preview highlighted files |
| ripgrep (`rg`), fd, fzf | Search text, find files and filter interactively |
| htop, tmux | Monitor processes and manage persistent sessions |
| zoxide | Jump to frequently used directories with `z` |

Homebrew installs the command-line utilities as formulae. Its curl may remain keg-only. Use `/opt/homebrew/opt/curl/bin/curl` to select it explicitly. The setup checks Homebrew receipts, standard iTerm locations and the regular MesloLGS NF font before installing. It leaves existing checkouts and installed packages at their current versions.

[Oh My Zsh](https://github.com/ohmyzsh/ohmyzsh) enables `git`, `docker`, `docker-compose`, `kubectl`, `helm`, `terraform`, `aws`, `gcloud`, `npm`, `node`, `golang`, `python`, `sudo` and `extract`. The corresponding runtimes and service CLIs are separate installations.

The module adds [zsh-completions](https://github.com/zsh-users/zsh-completions) to `fpath` before Oh My Zsh runs completion initialization. It enables [autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) as a plugin and loads [syntax highlighting](https://github.com/zsh-users/zsh-syntax-highlighting) last, after fzf and zoxide. Try Ctrl-R for history search or Ctrl-T for file selection.

Shortcuts are added only when the name is free. Use `els` for icons, `ell` for detailed listings with Git status, `et` for a two-level tree, `bcat` for highlighted output without paging, `lg` for lazygit and `tlist` for tmux sessions.

## Configuration and recovery

- The module adds Homebrew initialization to `~/.zprofile` if missing. It stages proposed files privately and checks syntax with `zsh -fn`.
- In `~/.zshrc`, a marked block before the Oh My Zsh loader selects Powerlevel10k and merges the current plugin array with the requested plugins at startup. Existing assignments remain in place. Completions and highlighting are removed from the runtime array for separate loading. Keep plugin declarations above the block and widget setup before highlighting.
- The module recognizes a standalone `source "$ZSH/oh-my-zsh.sh"` or equivalent dot command. It adds a loader if absent. It skips marked configuration on repeat runs and never edits `~/.p10k.zsh`.
- Before changing an existing file, the module creates a private sibling backup such as `~/.zshrc.bak.20261231-142500.1234`. To restore, copy the desired backup over the original and start a fresh shell. Backups can contain sensitive settings. Keep them local and out of Git. The installer requests no service credentials or SSH keys.

## Troubleshooting

- **Architecture error** — disable Open using Rosetta for the terminal and reopen it. Native Homebrew belongs in `/opt/homebrew`.
- **Missing commands** — open a new login shell and check `brew --prefix`. If an older fzf rejects `--zsh`, run `brew upgrade fzf`.
- **Custom dotfiles** — the module targets startup files in your home directory. For custom framework paths, export `ZSH` and `ZSH_CUSTOM` before installation to match your startup files. Review conditional loaders, separate plugin managers and manually sourced plugins for conflicts. Use a single standalone Oh My Zsh loader.
- **Missing glyphs** — restart iTerm2 and verify the font in the current profile. If necessary, inspect all four styles in Font Book.
- **Interrupted setup** — correct the reported problem and rerun. Inspect incomplete checkout directories before moving them aside. For malformed managed blocks, restore the pre-install backup first.

## Repository layout

```text
macos-dev-setup/
├── README.md
├── LICENSE
├── install.sh
├── scripts/
│   └── terminal.sh
└── .gitignore
```

## Adding a module

Create `scripts/<name>.sh` with `#!/bin/bash` and `set -euo pipefail`. Keep it compatible with Bash 3.2, check prerequisites, skip completed work and back up configuration before changes. Each module runs in a separate process, so initialize any required environment in that module. Add its basename without the extension to `modules` in `install.sh` in dependency order. A nonzero exit stops subsequent modules.

Future modules can cover language runtimes, cloud CLIs, DevOps tools, development applications, Git configuration and databases.

Run static checks with ShellCheck available on PATH.

```bash
for script in install.sh scripts/*.sh; do bash -n "$script" || exit 1; done
shellcheck install.sh scripts/*.sh
```
