#!/bin/bash

set -u

# ==========================================================
# BlankOn XFCE Theme Sync
# Generic Light/Dark Icon Theme Manager
# Automatic Variant Discovery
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
# Resolve selected theme using registry.
# ----------------------------------------------------------

resolve_registry() {
    local selected="$1"
    local base light dark

    [[ -f "$REGISTRY" ]] || return 1

    while IFS='|' read -r base light dark; do
        # Ignore comments and empty entries.
        [[ -z "$base" || "$base" == \#* ]] && continue

        # Remove Windows-style carriage return.
        dark="${dark//$'\r'/}"

        if [[ "$selected" == "$base" ||
              "$selected" == "$light" ||
              "$selected" == "$dark" ]]; then

            printf '%s|%s|%s\n' "$base" "$light" "$dark"
            return 0
        fi
    done < "$REGISTRY"

    return 1
}

# ----------------------------------------------------------
# Automatically discover Light/Dark variants.
#
# Supported naming conventions:
#
# Theme-Light / Theme-Dark
# Theme-light / Theme-dark
# Theme_Light / Theme_Dark
# Theme_light / Theme_dark
# Theme.Light / Theme.Dark
# Theme.light / Theme.dark
# ThemeLight / ThemeDark
# Themelight / Themedark
# ----------------------------------------------------------

discover_icon_variants() {
    local selected="$1"
    local base light dark
    local suffix light_suffix dark_suffix
    local candidate

    local suffix_pairs=(
        "-Light|-Dark"
        "-light|-dark"
        "_Light|_Dark"
        "_light|_dark"
        ".Light|.Dark"
        ".light|.dark"
        "Light|Dark"
        "light|dark"
    )

    local candidates=("$selected")

    # Registry has priority.
    if resolve_registry "$selected"; then
        return 0
    fi

    # Detect whether the selected theme is already a variant.
    for suffix in \
        "-Light" "-light" "_Light" "_light" ".Light" ".light" \
        "-Dark" "-dark" "_Dark" "_dark" ".Dark" ".dark" \
        "Light" "light" "Dark" "dark"; do

        if [[ "$selected" == *"$suffix" ]]; then
            candidate="${selected%"$suffix"}"

            if [[ -n "$candidate" ]]; then
                candidates+=("$candidate")
            fi
        fi
    done

    # Search for an installed Light/Dark pair.
    for base in "${candidates[@]}"; do

        for pair in "${suffix_pairs[@]}"; do

            IFS='|' read -r light_suffix dark_suffix <<< "$pair"

            light="${base}${light_suffix}"
            dark="${base}${dark_suffix}"

            if theme_exists "$light" && theme_exists "$dark"; then
                printf '%s|%s|%s\n' "$base" "$light" "$dark"
                return 0
            fi

        done
    done

    # No variant found: preserve original theme.
    printf '%s|%s|%s\n' "$selected" "$selected" "$selected"
}

# ----------------------------------------------------------
# Resolve selected theme into base theme.
# ----------------------------------------------------------

resolve_base_theme() {
    local selected="$1"
    local result base light dark

    result=$(discover_icon_variants "$selected")

    IFS='|' read -r base light dark <<< "$result"

    printf '%s\n' "$base"
}

# ----------------------------------------------------------
# Resolve Light/Dark variant.
# ----------------------------------------------------------

resolve_icon_variant() {
    local base_theme="$1"
    local mode="$2"

    local result base light dark

    result=$(discover_icon_variants "$base_theme")

    IFS='|' read -r base light dark <<< "$result"

    if [[ "$mode" == "true" ]]; then
        printf '%s\n' "$dark"
    else
        printf '%s\n' "$light"
    fi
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
    if [[ -z "$BASE_THEME" ||
          "$current_icon" != "$LAST_APPLIED" ]]; then

        BASE_THEME=$(resolve_base_theme "$current_icon")
    fi

    # Determine desired Light/Dark variant.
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
