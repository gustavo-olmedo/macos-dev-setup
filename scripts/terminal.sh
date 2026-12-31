#!/bin/bash
set -euo pipefail
set -E

info() { printf '  -> %s\n' "$*"; }
warn() { printf 'Warning: %s\n' "$*" >&2; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] ||
    die "Run in a native Apple Silicon macOS terminal with Rosetta disabled."
(( EUID != 0 )) || die "Run as your regular user without sudo."

work=$(mktemp -d "$HOME/.macos-dev-setup.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'die "Terminal setup failed at line $LINENO. See the preceding output."' ERR

install_prerequisites() {
    info "Checking Apple developer tools"
    if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find clang >/dev/null 2>&1; then
        xcode-select --install || warn "Check Software Update for Command Line Tools."
        die "Finish the Apple installer and rerun ./install.sh."
    fi

    if [[ ! -x /opt/homebrew/bin/brew ]]; then
        info "Installing Homebrew"
        /usr/bin/curl -fsSL --retry 3 https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
            -o "$work/homebrew.sh"
        /bin/bash "$work/homebrew.sh"
    fi
    local environment
    environment=$(/opt/homebrew/bin/brew shellenv bash)
    eval "$environment"
    [[ $(brew --prefix) == /opt/homebrew ]] || die "Expected native Homebrew in /opt/homebrew."
}

install_packages() {
    local package installed casks
    local formulas=(git wget curl jq yq tree htop fzf ripgrep fd bat eza lazygit zoxide tmux)
    [[ -x /bin/zsh ]] || formulas+=(zsh)
    installed=$(brew list --formula -1)
    casks=$(brew list --cask -1)
    for package in "${formulas[@]}"; do
        if ! grep -Fxq "$package" <<< "$installed"; then
            info "Installing $package"
            brew install --formula "$package" || die "Could not install $package."
        fi
    done
    if [[ ! -d /Applications/iTerm.app && ! -d $HOME/Applications/iTerm.app ]] &&
        ! grep -Fxq iterm2 <<< "$casks"; then
        info "Installing iTerm2"
        brew install --cask iterm2
    fi
    if [[ ! -f "$HOME/Library/Fonts/MesloLGS NF Regular.ttf" &&
          ! -f "/Library/Fonts/MesloLGS NF Regular.ttf" ]] &&
        ! grep -Fxq font-meslo-for-powerlevel10k <<< "$casks"; then
        info "Installing MesloLGS NF"
        brew install --cask font-meslo-for-powerlevel10k
    fi
}

clone_missing() {
    local repo=$1 target=$2 entry=$3
    [[ -e $target/$entry ]] && return
    [[ ! -e $target && ! -L $target ]] || die "Incomplete checkout at $target. Inspect it before retrying."
    info "Installing $repo"
    mkdir -p "$(dirname "$target")"
    git clone --depth 1 "https://github.com/$repo.git" "$work/checkout"
    [[ -e $work/checkout/$entry ]] || die "Missing $entry in $repo."
    mv "$work/checkout" "$target"
}

install_shell() {
    local omz=${ZSH:-$HOME/.oh-my-zsh} custom plugin
    custom=${ZSH_CUSTOM:-$omz/custom}
    clone_missing ohmyzsh/ohmyzsh "$omz" oh-my-zsh.sh
    clone_missing romkatv/powerlevel10k "$custom/themes/powerlevel10k" powerlevel10k.zsh-theme
    clone_missing zsh-users/zsh-completions "$custom/plugins/zsh-completions" src
    for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
        clone_missing "zsh-users/$plugin" "$custom/plugins/$plugin" "$plugin.plugin.zsh"
    done
}

# Stage edits privately. Keep symlinks intact by writing through them.
save_config() {
    local file=$1 candidate=$2 backup
    zsh -fn "$candidate" || die "Zsh rejected the proposed $file. Original unchanged."
    if [[ -f $file ]]; then
        if cmp -s "$file" "$candidate"; then return; fi
        backup="$file.bak.$(date +%Y%m%d-%H%M%S).$$"
        (umask 077; set -C; cat "$file" > "$backup")
        info "Saved $backup"
        if [[ -L $file ]]; then
            cat "$candidate" > "$file" || die "Restore $file from $backup."
            return
        fi
        chmod "$(stat -f '%Lp' "$file")" "$candidate"
    fi
    mv "$candidate" "$file"
    info "Updated $file"
}

configure_shell() {
    local profile=$HOME/.zprofile rc=$HOME/.zshrc file original=$work/original
    for file in "$profile" "$rc"; do
        if [[ -e $file || -L $file ]]; then
            [[ -f $file && -r $file && -w $file ]] || die "Check permissions or broken link at $file."
        fi
    done
    umask 077
    if [[ ! -f $profile ]] || ! grep -Eq '^[^#]*brew[[:space:]]+shellenv' "$profile"; then
        if [[ -f $profile ]]; then cat "$profile" > "$work/profile"; fi
        cat >> "$work/profile" <<'ZSH'

# macos-dev-setup Homebrew
eval "$(/opt/homebrew/bin/brew shellenv zsh)"
ZSH
        save_config "$profile" "$work/profile"
    fi

    : > "$original"
    if [[ -f $rc ]]; then cat "$rc" > "$original"; fi
    if grep -Fxq '# >>> macos-dev-setup plugins >>>' "$original"; then
        grep -Fxq '# <<< macos-dev-setup terminal <<<' "$original" ||
            die "Incomplete managed configuration in $rc."
        info "Zsh configuration already present"
        return
    fi

    cat > "$work/plugins" <<'ZSH'
# >>> macos-dev-setup plugins >>>
[[ -x /opt/homebrew/bin/brew && ${commands[brew]:-} != /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv zsh)"
export ZSH="${ZSH:-$HOME/.oh-my-zsh}"
ZSH_CUSTOM="${ZSH_CUSTOM:-$ZSH/custom}"
ZSH_THEME="powerlevel10k/powerlevel10k"
typeset -aU fpath plugins
fpath=("$ZSH_CUSTOM/plugins/zsh-completions/src" $fpath)
# Oh My Zsh runs compinit. Load highlighting separately after widget setup.
plugins=("${(@)plugins:#zsh-completions}")
plugins=("${(@)plugins:#zsh-syntax-highlighting}")
plugins+=(git docker docker-compose kubectl helm terraform aws gcloud npm node
          golang python sudo extract zsh-autosuggestions)
# <<< macos-dev-setup plugins <<<
ZSH

    # Insert immediately before a conventional loader, preserving plugin assignments.
    local loader='^[[:space:]]*(source|[.])[[:space:]]+[^;#]*oh-my-zsh[.]sh["\047]?[[:space:]]*(#.*)?$'
    if grep -Eq '^[^#]*oh-my-zsh\.sh' "$original"; then
        awk -v loader="$loader" -v block="$work/plugins" '
            /^[^#]*oh-my-zsh\.sh/ {
                if ($0 !~ loader || seen++) exit 1
                while ((result = getline line < block) > 0) print line
                if (result < 0) exit 1
                close(block)
            }
            { print }
        ' "$original" > "$work/rc" || die "Use one standalone Oh My Zsh source line in $rc."
    else
        {
            cat "$original"
            printf '\n'
            cat "$work/plugins"
            echo "source \"\$ZSH/oh-my-zsh.sh\""
        } > "$work/rc"
    fi

    printf '\n# >>> macos-dev-setup terminal >>>\n' >> "$work/rc"
    if ! grep -Eq '^[^#]*(source|[[:space:]]\.)[[:space:]]+[^#]*\.p10k\.zsh|^\.[[:space:]]+.*\.p10k\.zsh' "$original"; then
        cat >> "$work/rc" <<'ZSH'
[[ ! -r ~/.p10k.zsh ]] || source ~/.p10k.zsh
ZSH
    fi
    if ! grep -Eq '^[^#]*(fzf --zsh|\.fzf\.zsh)' "$original"; then
        cat >> "$work/rc" <<'ZSH'
(( $+functions[fzf-file-widget] )) || source <(fzf --zsh)
ZSH
    fi
    if ! grep -Eq '^[^#]*zoxide init zsh' "$original"; then
        cat >> "$work/rc" <<'ZSH'
(( $+functions[__zoxide_z] )) || eval "$(zoxide init zsh)"
ZSH
    fi
    cat >> "$work/rc" <<'ZSH'
whence els >/dev/null || alias els='eza --icons'
whence ell >/dev/null || alias ell='eza -lah --git'
whence et >/dev/null || alias et='eza --tree --level=2'
whence bcat >/dev/null || alias bcat='bat --paging=never'
whence lg >/dev/null || alias lg='lazygit'
whence tlist >/dev/null || alias tlist='tmux list-sessions'
(( $+functions[_zsh_highlight] )) || source "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
# <<< macos-dev-setup terminal <<<
ZSH
    save_config "$rc" "$work/rc"
}

install_prerequisites
info "Checking Homebrew packages"
install_packages
info "Checking Zsh framework and plugins"
install_shell
info "Configuring Zsh"
configure_shell
