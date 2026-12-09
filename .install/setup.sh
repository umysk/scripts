#!/usr/bin/env bash
set -euo pipefail

# Scripts Directory Setup/Uninstall
# Install location: ~/.local/scripts
# Usage: .install/setup.sh [install|uninstall [--yes]]

INSTALL_DIR="$HOME/.local/scripts"
# Repo root is the parent of the .install/ directory this script lives in
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

ZSH_SETUP_REPO="ssh://git@gitlab.example.com:2222/mygroup/zsh_setup.git"
# fbat / fcode / rbat / rcode use fzf's transform action and $FZF_PROMPT (fzf 0.46+)
FZF_MIN_VERSION="0.46"

SHELL_CONFIGS=(
    "$HOME/.bashrc"
    "$HOME/.zshrc"
)

show_usage() {   # $1: 終了コード (既定 1 = 引数の誤り)
    echo "Usage: $0 [install|uninstall [--yes]]"
    echo "  install         - Add ~/.local/scripts to PATH in bash and zsh configs (default)"
    echo "  uninstall       - Remove ~/.local/scripts from PATH configs"
    echo "  uninstall --yes - Same, and delete ~/.local/scripts without asking"
    echo "  -h, --help      - Show this help"
    exit "${1:-1}"
}

add_to_config() {
    local config_file="$1"
    local marker="# scripts: $INSTALL_DIR"
    local export_line="export PATH=\"$INSTALL_DIR:\$PATH\""

    [ -f "$config_file" ] || { echo "  skipped (not found): $config_file"; return 0; }

    if grep -qF "$marker" "$config_file"; then
        echo "  already configured: $config_file"
        return 0
    fi

    printf '\n%s\n%s\n' "$marker" "$export_line" >> "$config_file"
    echo "  added to: $config_file"
}

remove_from_config() {
    local config_file="$1"
    local marker="# scripts: $INSTALL_DIR"

    [ -f "$config_file" ] || { echo "  skipped (not found): $config_file"; return 0; }

    if ! grep -qF "$marker" "$config_file"; then
        echo "  not configured: $config_file"
        return 0
    fi

    local backup="${config_file}.bak.$(date +%Y%m%d_%H%M%S)"
    cp "$config_file" "$backup"
    sed -i "\|$marker|{N;d}" "$config_file"
    echo "  removed from: $config_file (backup: $backup)"
}

# Remove staging directories left by an interrupted install (e.g. kill -9, power loss),
# where the EXIT trap could not run. Only names exactly matching the mktemp pattern
# ".scripts.XXXXXX" (6 alphanumerics) directly under the parent of INSTALL_DIR are removed.
# (zsh_setup uses the same pattern for its staging directory.)
cleanup_stale_stage_dirs() {
    local parent d
    parent="$(dirname "$INSTALL_DIR")"
    [ -d "$parent" ] || return 0
    while IFS= read -r -d '' d; do
        echo "  removing leftover staging directory: $d"
        rm -rf -- "$d"
    done < <(find "$parent" -mindepth 1 -maxdepth 1 -type d \
                 -regextype posix-extended -regex '.*/\.scripts\.[A-Za-z0-9]{6}' -print0)
}

# Stop before changing anything in these cases:
# - INSTALL_DIR is a symbolic link (e.g. to a development repository):
#   removing .git, or "move and delete the original", would delete the link target's .git or the whole repository.
# - REPO_DIR is INSTALL_DIR under another name (e.g. ~/.local itself is a link and this was run through its target):
#   "move and delete the original" would delete the installation itself.
check_install_dir() {
    if [ -L "$INSTALL_DIR" ]; then
        echo "Error: $INSTALL_DIR is a symbolic link (-> $(readlink "$INSTALL_DIR"))." >&2
        echo "  install would delete .git or files in the link target, so nothing was changed." >&2
        echo "  To use the scripts through the link, add $INSTALL_DIR to PATH manually (README: 手動設定)." >&2
        exit 1
    fi
    if [ "$REPO_DIR" != "$INSTALL_DIR" ] && [ -d "$INSTALL_DIR" ] &&
       [ "$(cd "$REPO_DIR" && pwd -P)" = "$(cd "$INSTALL_DIR" && pwd -P)" ]; then
        echo "Error: $REPO_DIR is the same directory as $INSTALL_DIR (through a symbolic link)." >&2
        echo "  Nothing was changed. Run it as: $INSTALL_DIR/.install/setup.sh install" >&2
        exit 1
    fi
}

move_to_install_dir() {
    echo "Moving files to $INSTALL_DIR ..."
    local parent
    parent="$(dirname "$INSTALL_DIR")"
    mkdir -p "$parent"

    # Copy into a staging directory first, then swap it in.
    # Copying over an existing INSTALL_DIR would leave behind scripts that were removed or renamed.
    # The staging directory is created next to INSTALL_DIR so that mv is just a rename.
    STAGE_DIR=$(mktemp -d "$parent/.scripts.XXXXXX")
    # Do not leave the staging directory behind on error / Ctrl-C / SIGTERM / SIGHUP
    trap '[ -n "${STAGE_DIR:-}" ] && rm -rf "$STAGE_DIR"' EXIT

    # Copy all files (including dotfiles) except .git (any failure stops here via set -e; nothing is changed yet)
    for item in "$REPO_DIR"/.[!.]* "$REPO_DIR"/*; do
        [ -e "$item" ] || continue
        [ "$(basename "$item")" = ".git" ] && continue
        cp -r "$item" "$STAGE_DIR/"
    done
    chmod 755 "$STAGE_DIR"   # mktemp -d creates it with 700

    # Replace the old installation only after everything has been copied
    rm -rf "$INSTALL_DIR"
    mv "$STAGE_DIR" "$INSTALL_DIR"
    STAGE_DIR=""

    # Remove original directory
    rm -rf "$REPO_DIR"
    echo "  moved and deleted: $REPO_DIR"
    echo ""
}

# Script files are regular files whose first line is a shebang (#!)
is_script() {
    [ -f "$1" ] && [ "$(head -c 2 "$1")" = "#!" ]
}

# Version compare: succeeds if $1 >= $2 (e.g. version_ge 0.75.0 0.46)
version_ge() {
    [ "$(printf '%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]
}

# Print the path of the fzf that the user's interactive zsh will use.
# Runs `zsh -i` so that .zshrc / .zshrc.local / ~/.fzf.zsh are loaded exactly as in a real terminal.
# Falls back to the current PATH only when zsh is unavailable or gives no answer (e.g. timeout);
# if zsh answers "not found", that answer is trusted.
find_user_fzf() {
    local out=""
    if command -v zsh &>/dev/null; then
        out=$(timeout 10 zsh -i -c 'print -r -- "__FZF_PATH__=$(whence -p fzf)"' </dev/null 2>/dev/null \
            | grep -a '__FZF_PATH__=' | tail -n 1) || true
    fi
    if [ -n "$out" ]; then
        printf '%s' "${out#*__FZF_PATH__=}"
    else
        command -v fzf 2>/dev/null || true
    fi
}

# Warn about anything that keeps the scripts from working (never aborts the install)
check_deps() {
    # cmd:scripts_that_need_it  (fzf is checked separately below)
    local deps=(
        "zsh:all scripts except .install/setup.sh"
        "fdfind:fbat fcode rmzone"
        "batcat:fbat fcode rbat rcode"
        "less:fbat rbat"
        "rg:rbat rcode"
        "curl:fclone devcon_add"
        "jq:fclone devcon_add"
        "git:fclone devcon_add devcon_update"
        "ssh:fssh fclone devcon_add devcon_update"
        "docker:fdexec"
        "code:fcode rcode"
    )
    # Commands that zsh_setup does not install
    local not_by_zsh_setup=" docker code "

    local missing=() warnings=()
    local suggest_zsh_setup=false need_separate=false

    for entry in "${deps[@]}"; do
        local cmd="${entry%%:*}"
        local scripts="${entry##*:}"
        if ! command -v "$cmd" &>/dev/null; then
            missing+=("  $cmd  (used by: $scripts)")
            if [[ "$not_by_zsh_setup" == *" $cmd "* ]]; then
                need_separate=true
            else
                suggest_zsh_setup=true
            fi
        fi
    done

    # fzf: look it up the way the user's interactive zsh will, then check the version
    local fzf_path fzf_ver
    fzf_path=$(find_user_fzf)
    if [ -z "$fzf_path" ]; then
        missing+=("  fzf  (used by: fbat fclone fcode fdexec fenv fssh rbat rcode devcon_add)")
        suggest_zsh_setup=true
    else
        fzf_ver=$("$fzf_path" --version 2>/dev/null | awk '{print $1}') || true
        if [ -z "$fzf_ver" ] || ! version_ge "$fzf_ver" "$FZF_MIN_VERSION"; then
            warnings+=("Warning: fzf ${fzf_ver:-(unknown version)} at $fzf_path is too old; $FZF_MIN_VERSION or later is required by: fbat fcode rbat rcode")
            suggest_zsh_setup=true
        fi
    fi

    # Shell configs: without either file, PATH is not configured at all
    if [ ! -f "$HOME/.bashrc" ] && [ ! -f "$HOME/.zshrc" ]; then
        warnings+=("Warning: neither ~/.bashrc nor ~/.zshrc exists, so $INSTALL_DIR was not added to PATH." \
                   "  Create ~/.zshrc (or ~/.bashrc) and run this script again.")
        suggest_zsh_setup=true
    fi

    if [ ${#missing[@]} -gt 0 ]; then
        echo "Warning: the following commands are not installed:"
        printf '%s\n' "${missing[@]}"
        echo ""
    fi
    if [ ${#warnings[@]} -gt 0 ]; then
        printf '%s\n' "${warnings[@]}"
        echo ""
    fi

    if [ "$suggest_zsh_setup" = true ]; then
        echo "Recommended: set up the environment with zsh_setup"
        echo "  (installs zsh, fzf, fd, bat, less, ripgrep, jq, curl, git, ssh and creates ~/.zshrc)"
        echo "    git clone $ZSH_SETUP_REPO ~/zsh_setup"
        echo "    cd ~/zsh_setup && ./install.sh            # already installed: git pull && ./install.sh --update"
        echo ""
    fi
    if [ "$need_separate" = true ]; then
        echo "Note: docker and code (VS Code) are not installed by zsh_setup; install them separately if needed."
        echo ""
    fi
}

do_install() {
    check_install_dir
    cleanup_stale_stage_dirs

    if [ "$REPO_DIR" != "$INSTALL_DIR" ]; then
        echo "This script is at: $REPO_DIR"
        echo "Install location:  $INSTALL_DIR"
        [ -d "$INSTALL_DIR" ] && echo "  (existing $INSTALL_DIR will be replaced)"
        echo ""
        read -r -p "Move files to $INSTALL_DIR and delete original? [y/N] " reply
        if [[ ! "$reply" =~ ^[Yy]$ ]]; then
            echo "Aborted."
            exit 1
        fi
        move_to_install_dir
    fi

    # .git を削除 (git管理下にしない)
    rm -rf "$INSTALL_DIR/.git"

    echo "Installing: $INSTALL_DIR"
    echo ""

    # スクリプトファイルに実行権限を付与
    for f in "$INSTALL_DIR"/*; do
        is_script "$f" && chmod +x "$f"
    done

    for config in "${SHELL_CONFIGS[@]}"; do
        add_to_config "$config"
    done

    echo ""
    check_deps

    echo "Done. Reload your shell or run:"
    echo "  source ~/.bashrc   # for bash"
    echo "  source ~/.zshrc    # for zsh"
    echo ""
    echo "Available scripts:"
    for f in "$INSTALL_DIR"/*; do
        is_script "$f" && basename "$f"
    done

    echo ""
    echo "Note: fclone and devcon_add require ~/.ssh/gitlab_access_token"
    echo "  Create the file with the following content:"
    echo "    GITLAB_URL=\"https://gitlab.example.com\""
    echo "    GITLAB_TOKEN=\"your-personal-access-token\""
    echo "  Then set permissions:"
    echo "    chmod 600 ~/.ssh/gitlab_access_token"
    echo "  How to get GitLab Personal Access Token:"
    echo "    1. Login to your GitLab instance"
    echo "    2. Go to: User Settings > Access Tokens"
    echo "    3. Create a new token with 'read_api' and 'read_repository' scopes"
    echo "    4. Copy the token and save it in the config file"
}

do_uninstall() {
    local assume_yes="$1"
    echo "Uninstalling: $INSTALL_DIR"
    echo ""

    for config in "${SHELL_CONFIGS[@]}"; do
        remove_from_config "$config"
    done

    if [ -d "$INSTALL_DIR" ]; then
        echo ""
        local reply=""
        if [ "$assume_yes" = true ]; then
            reply=y
        else
            read -r -p "Delete $INSTALL_DIR? [y/N] " reply
        fi
        if [[ "$reply" =~ ^[Yy]$ ]]; then
            rm -rf "$INSTALL_DIR"
            echo "  deleted: $INSTALL_DIR"
        fi
    fi

    echo ""
    echo "Note: ~/.ssh/gitlab_access_token is not deleted automatically."
    echo "  If no longer needed, remove it manually:"
    echo "    rm ~/.ssh/gitlab_access_token"
    echo ""
    echo "Done. Reload your shell or open a new terminal."
}

# 引数は何かを変更する前にすべて確認する (打ち間違いで確認なしの削除にならないよう、未知の引数はエラー)
ACTION="${1:-install}"
case "$ACTION $#" in
    "-h 1"|"--help 1")           show_usage 0 ;;
    "install 0"|"install 1")     do_install ;;
    "uninstall 1")               do_uninstall false ;;
    "uninstall 2")
        [ "$2" = "--yes" ] || show_usage
        do_uninstall true ;;
    *)                           show_usage ;;
esac
