#!/usr/bin/env bash
# Print every desktop file in one pass, for lib/apps.mjs to parse.
#
# Directories are printed in priority order: XDG_DATA_HOME, then XDG_DATA_DIRS.
# Records start with \x1e, and fields inside a record are separated by \x1f:
#   \x1eT<TryExec value whose program exists>
#   \x1eX<contents of an xdg-terminals.list, highest priority first>
#   \x1eF<desktop file ID>\x1f<file contents>
set -uo pipefail
shopt -s nullglob

data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
IFS=: read -ra data_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
IFS=: read -ra config_dirs <<< "${XDG_CONFIG_HOME:-$HOME/.config}:${XDG_CONFIG_DIRS:-/etc/xdg}"

declare -A seen
app_dirs=()
for dir in "$data_home" "${data_dirs[@]}"; do
    dir="${dir%/}"
    [[ -n $dir && -z ${seen[$dir]:-} && -d $dir/applications ]] || continue
    seen[$dir]=1
    app_dirs+=("$dir/applications")
done

for dir in "${config_dirs[@]}"; do
    for list in "$dir"/*-xdg-terminals.list "$dir/xdg-terminals.list"; do
        [[ -r $list ]] && printf '\x1eX%s' "$(< "$list")"
    done
done

((${#app_dirs[@]})) || exit 0

while IFS= read -r program; do
    type -P -- "$program" >/dev/null && printf '\x1eT%s' "$program"
done < <(grep -rhs --include='*.desktop' '^TryExec' "${app_dirs[@]}" \
    | sed -E 's/^TryExec[[:space:]]*=[[:space:]]*//; s/[[:space:]]+$//' | sort -u)

for dir in "${app_dirs[@]}"; do
    # -L: flatpak and NixOS export desktop files as symlinks
    find -L "$dir" -type f -name '*.desktop' -print0 2>/dev/null | sort -z \
        | xargs -0 -r gawk -v root="$dir/" '
            BEGINFILE {
                if (ERRNO) { nextfile }
                id = substr(FILENAME, length(root) + 1)
                gsub("/", ".", id)
                printf "\x1eF%s\x1f", id
            }
            { print }
        '
done
exit 0
