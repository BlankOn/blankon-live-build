#!/bin/bash

set -u

# ==========================================================
# BlankOn XFCE Theme Sync
# Generic Light/Dark Icon Theme Manager
# ==========================================================

PANEL_CHANNEL="xfce4-panel"
MODE_PROPERTY="/panels/dark-mode"

ICON_CHANNEL="xsettings"
ICON_PROPERTY="/Net/IconThemeName"

REGISTRY="/usr/share/blankon/theme-sync/icon-theme-pairs.conf"

WHISKER_PLUGIN="plugin-1"

LIGHT_LOGO="/usr/share/pixmaps/blankon-logo-text-black-bg-white-mono.svg"
DARK_LOGO="/usr/share/pixmaps/blankon-logo-text-white-bg-black-mono.svg"

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/blankon"
STATE_FILE="$STATE_DIR/theme-sync.state"
LOCK_FILE="$STATE_DIR/theme-sync.lock"

mkdir -p "$STATE_DIR"

# ----------------------------------------------------------
# Check whether an icon theme is installed.
# ----------------------------------------------------------

theme_exists() {
    local theme="$1"
    local directory

    local search_paths=(
        "${HOME}/.local/share/icons"
        "${HOME}/.icons"
        "/usr/local/share/icons"
        "/usr/share/icons"
    )

    for directory in "${search_paths[@]}"; do
        if [[ -f "$directory/$theme/index.theme" ]]; then
            return 0
        fi
    done

    return 1
}

# ----------------------------------------------------------
# Resolve selected theme into its base theme.
# ----------------------------------------------------------

resolve_base_theme() {
    local selected="$1"
    local base light dark

    [[ -f "$REGISTRY" ]] || {
        echo "$selected"
        return
    }

    while IFS='|' read -r base light dark; do
        [[ -z "$base" || "$base" == \#* ]] && continue

        if [[ "$selected" == "$base" ||
              "$selected" == "$light" ||
              "$selected" == "$dark" ]]; then
            echo "$base"
            return
        fi
    done < "$REGISTRY"

    # Unknown theme: preserve original selection.
    echo "$selected"
}

# ----------------------------------------------------------
# Resolve Light/Dark variant from registry.
# ----------------------------------------------------------

resolve_icon_variant() {
    local base_theme="$1"
    local mode="$2"

    local base light dark

    [[ -f "$REGISTRY" ]] || {
        echo "$base_theme"
        return
    }

    while IFS='|' read -r base light dark; do
        [[ -z "$base" || "$base" == \#* ]] && continue

        if [[ "$base_theme" == "$base" ]]; then
            if [[ "$mode" == "true" ]]; then
                echo "$dark"
            else
                echo "$light"
            fi
            return
        fi
    done < "$REGISTRY"

    # Theme not registered: do not modify it.
    echo "$base_theme"
}

# ----------------------------------------------------------
# Load saved state.
# ----------------------------------------------------------

load_state() {
    BASE_THEME=""
    LAST_APPLIED=""

    if [[ -f "$STATE_FILE" ]]; then
        IFS='|' read -r BASE_THEME LAST_APPLIED < "$STATE_FILE"
    fi
}

# ----------------------------------------------------------
# Save state atomically.
# ----------------------------------------------------------

save_state() {
    local temporary_file="${STATE_FILE}.tmp"

    printf '%s|%s\n' "$BASE_THEME" "$LAST_APPLIED" \
        > "$temporary_file"

    mv "$temporary_file" "$STATE_FILE"
}

# ----------------------------------------------------------
# Apply theme.
# ----------------------------------------------------------

apply_theme() {
    # Prevent overlapping executions from both monitors.
    exec 9>"$LOCK_FILE"
    flock -n 9 || return

    local mode current_icon target_icon logo

    mode=$(xfconf-query -c "$PANEL_CHANNEL" \
        -p "$MODE_PROPERTY" 2>/dev/null) || return

    current_icon=$(xfconf-query -c "$ICON_CHANNEL" \
        -p "$ICON_PROPERTY" 2>/dev/null) || return

    load_state

    # Detect manual theme selection.
    if [[ -z "$BASE_THEME" ]]; then
        BASE_THEME=$(resolve_base_theme "$current_icon")

    elif [[ "$current_icon" != "$LAST_APPLIED" ]]; then
        BASE_THEME=$(resolve_base_theme "$current_icon")
    fi

    # Resolve desired variant.
    target_icon=$(resolve_icon_variant "$BASE_THEME" "$mode")

    # Preserve current theme if requested variant is unavailable.
    if ! theme_exists "$target_icon"; then
        target_icon="$current_icon"
    fi

    # Save expected state before changing xfconf.
    LAST_APPLIED="$target_icon"
    save_state

    # Apply icon theme.
    if [[ "$current_icon" != "$target_icon" ]]; then
        xfconf-query -c "$ICON_CHANNEL" \
            -p "$ICON_PROPERTY" -s "$target_icon"
    fi

    # Synchronize BlankOn Whisker logo.
    if [[ "$mode" == "true" ]]; then
        logo="$DARK_LOGO"
    else
        logo="$LIGHT_LOGO"
    fi

    if [[ -f "$logo" ]]; then
        xfconf-query -c "$PANEL_CHANNEL" \
            -p "/plugins/$WHISKER_PLUGIN/button-icon" \
            -s "$logo"
    fi
}

# ----------------------------------------------------------
# Initial synchronization.
# ----------------------------------------------------------

apply_theme

# ----------------------------------------------------------
# Monitor Light/Dark mode changes.
# ----------------------------------------------------------

xfconf-query -c "$PANEL_CHANNEL" \
    -p "$MODE_PROPERTY" --monitor |
while IFS= read -r _; do
    apply_theme
done &

MODE_PID=$!

# ----------------------------------------------------------
# Monitor manual icon theme changes.
# ----------------------------------------------------------

xfconf-query -c "$ICON_CHANNEL" \
    -p "$ICON_PROPERTY" --monitor |
while IFS= read -r _; do
    apply_theme
done &

ICON_PID=$!

wait
