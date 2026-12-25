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

LIGHT_LOGO="/usr/share/pixmaps/blankon-logo-text.svg"
DARK_LOGO="/usr/share/pixmaps/blankon-logo-text-dark.svg"

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/blankon"
STATE_FILE="$STATE_DIR/theme-sync.state"

mkdir -p "$STATE_DIR"

# ----------------------------------------------------------
# Check installed icon theme.
# ----------------------------------------------------------

theme_exists() {
    local theme="$1"
    local directory

    local search_paths=(
        "$HOME/.local/share/icons"
        "$HOME/.icons"
        "/usr/local/share/icons"
        "/usr/share/icons"
    )

    for directory in "${search_paths[@]}"; do
        [[ -f "$directory/$theme/index.theme" ]] && return 0
    done

    return 1
}

# ----------------------------------------------------------
# Resolve selected theme into base theme.
# ----------------------------------------------------------

resolve_base_theme() {
    local selected="$1"
    local base light dark

    [[ -f "$REGISTRY" ]] || {
        printf '%s\n' "$selected"
        return
    }

    while IFS='|' read -r base light dark; do
        [[ -z "$base" || "$base" == \#* ]] && continue

        if [[ "$selected" == "$base" ||
              "$selected" == "$light" ||
              "$selected" == "$dark" ]]; then
            printf '%s\n' "$base"
            return
        fi
    done < "$REGISTRY"

    printf '%s\n' "$selected"
}

# ----------------------------------------------------------
# Resolve Light/Dark variant.
# ----------------------------------------------------------

resolve_icon_variant() {
    local base_theme="$1"
    local mode="$2"

    local base light dark

    [[ -f "$REGISTRY" ]] || {
        printf '%s\n' "$base_theme"
        return
    }

    while IFS='|' read -r base light dark; do
        [[ -z "$base" || "$base" == \#* ]] && continue

        if [[ "$base_theme" == "$base" ]]; then
            if [[ "$mode" == "true" ]]; then
                printf '%s\n' "$dark"
            else
                printf '%s\n' "$light"
            fi
            return
        fi
    done < "$REGISTRY"

    printf '%s\n' "$base_theme"
}

# ----------------------------------------------------------
# Read saved state.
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
# Set XFConf property, create if missing.
# ----------------------------------------------------------

set_property() {
    local channel="$1"
    local property="$2"
    local value="$3"

    if xfconf-query -c "$channel" -p "$property" >/dev/null 2>&1; then
        xfconf-query -c "$channel" -p "$property" -s "$value"
    else
        xfconf-query -c "$channel" \
            -p "$property" --create -t string -s "$value"
    fi
}

# ----------------------------------------------------------
# Apply theme and logo.
# ----------------------------------------------------------

apply_theme() {
    local mode current_icon target_icon logo current_logo

    mode=$(xfconf-query -c "$PANEL_CHANNEL" \
        -p "$MODE_PROPERTY" 2>/dev/null) || return

    current_icon=$(xfconf-query -c "$ICON_CHANNEL" \
        -p "$ICON_PROPERTY" 2>/dev/null) || return

    load_state

    # Detect manual icon theme selection.
    if [[ -z "$BASE_THEME" ]]; then
        BASE_THEME=$(resolve_base_theme "$current_icon")

    elif [[ "$current_icon" != "$LAST_APPLIED" ]]; then
        BASE_THEME=$(resolve_base_theme "$current_icon")
    fi

    # Determine desired icon variant.
    target_icon=$(resolve_icon_variant "$BASE_THEME" "$mode")

    # Keep current theme if requested variant is unavailable.
    if ! theme_exists "$target_icon"; then
        target_icon="$current_icon"
    fi

    # Apply icon theme if necessary.
    if [[ "$current_icon" != "$target_icon" ]]; then
        if xfconf-query -c "$ICON_CHANNEL" \
            -p "$ICON_PROPERTY" -s "$target_icon" >/dev/null 2>&1; then
            current_icon="$target_icon"
        fi
    fi

    LAST_APPLIED="$current_icon"

    # Select BlankOn Whisker logo.
    if [[ "$mode" == "true" ]]; then
        logo="$DARK_LOGO"
    else
        logo="$LIGHT_LOGO"
    fi

    # Update logo only when it actually changes.
    if [[ -f "$logo" ]]; then
        current_logo=$(xfconf-query -c "$PANEL_CHANNEL" \
            -p "/plugins/$WHISKER_PLUGIN/button-icon" \
            2>/dev/null || true)

        if [[ "$current_logo" != "$logo" ]]; then
            set_property "$PANEL_CHANNEL" \
                "/plugins/$WHISKER_PLUGIN/button-icon" "$logo"
        fi
    fi

    save_state
}

# ----------------------------------------------------------
# Main loop.
# ----------------------------------------------------------

while true; do
    apply_theme
    sleep 1
done
