#!/bin/bash

set -u

# ==========================================================
# BlankOn XFCE Theme Sync
# Generic Light/Dark Icon Theme Manager
# Automatic Variant Discovery
# User Icon Theme Selection Support
# User Custom Whisker Logo Support
# ==========================================================

PANEL_CHANNEL="xfce4-panel"
MODE_PROPERTY="/panels/dark-mode"

ICON_CHANNEL="xsettings"
ICON_PROPERTY="/Net/IconThemeName"

REGISTRY="/usr/share/blankon/theme-sync/icon-theme-pairs.conf"

WHISKER_PLUGIN="plugin-1"
WHISKER_PROPERTY="/plugins/$WHISKER_PLUGIN/button-icon"

LIGHT_LOGO="/usr/share/pixmaps/blankon-logo-text.svg"
DARK_LOGO="/usr/share/pixmaps/blankon-logo-text-dark.svg"

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/blankon"
STATE_FILE="$STATE_DIR/theme-sync.state"
LOGO_CONFIG="$STATE_DIR/whisker-logo.conf"

mkdir -p "$STATE_DIR"

# ----------------------------------------------------------
# Check installed icon theme.
# ----------------------------------------------------------

theme_exists() {
    local theme="$1"
    local directory

    [[ -n "$theme" ]] || return 1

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
# Detect Light/Dark mode from XFCE panel.
#
# false = Light Mode
# true  = Dark Mode
# ----------------------------------------------------------

detect_interface_mode() {
    local mode

    mode=$(xfconf-query -c "$PANEL_CHANNEL" \
        -p "$MODE_PROPERTY" 2>/dev/null) || return 1

    case "$mode" in
        true|1)
            printf 'true\n'
            ;;
        false|0)
            printf 'false\n'
            ;;
        *)
            return 1
            ;;
    esac
}

# ----------------------------------------------------------
# Resolve selected theme using registry.
#
# Format:
# Base|Light|Dark
# ----------------------------------------------------------

resolve_registry() {
    local selected="$1"
    local base light dark

    [[ -f "$REGISTRY" ]] || return 1

    while IFS='|' read -r base light dark; do
        base="${base//$'\r'/}"
        light="${light//$'\r'/}"
        dark="${dark//$'\r'/}"

        [[ -z "$base" || "$base" == \#* ]] && continue

        if [[ "$selected" == "$base" ||
              "$selected" == "$light" ||
              "$selected" == "$dark" ]]; then

            # Both variants must be installed.
            if theme_exists "$light" && theme_exists "$dark"; then
                printf '%s|%s|%s\n' "$base" "$light" "$dark"
                return 0
            fi
        fi

    done < "$REGISTRY"

    return 1
}

# ----------------------------------------------------------
# Automatically discover Light/Dark variants.
#
# Supported naming conventions:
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
    local candidate pair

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

    # Detect whether selected theme is already a variant.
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

    # Search installed Light/Dark pairs.
    for base in "${candidates[@]}"; do
        for pair in "${suffix_pairs[@]}"; do

            IFS='|' read -r light_suffix dark_suffix <<< "$pair"

            light="${base}${light_suffix}"
            dark="${base}${dark_suffix}"

            # Require both variants to exist.
            if theme_exists "$light" && theme_exists "$dark"; then
                printf '%s|%s|%s\n' "$base" "$light" "$dark"
                return 0
            fi
        done
    done

    # No valid pair found:
    # Preserve the exact user-selected theme.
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
# Apply Light/Dark variant.
#
# Light mode -> Light icon
# Dark mode  -> Dark icon
#
# If no variants exist, preserve selected theme.
# ----------------------------------------------------------

resolve_icon_variant() {
    local base_theme="$1"
    local mode="$2"

    local result base light dark

    result=$(discover_icon_variants "$base_theme")

    IFS='|' read -r base light dark <<< "$result"

    # No Light/Dark pair available.
    if [[ "$light" == "$dark" ]]; then
        printf '%s\n' "$base_theme"
        return
    fi

    if [[ "$mode" == "true" ]]; then
        printf '%s\n' "$dark"
    else
        printf '%s\n' "$light"
    fi
}

# ----------------------------------------------------------
# Read saved state.
#
# Fields:
# BASE_THEME|LAST_APPLIED|LAST_LOGO_APPLIED
# ----------------------------------------------------------

load_state() {
    BASE_THEME=""
    LAST_APPLIED=""
    LAST_LOGO_APPLIED=""

    if [[ -f "$STATE_FILE" ]]; then
        IFS='|' read -r \
            BASE_THEME LAST_APPLIED LAST_LOGO_APPLIED \
            < "$STATE_FILE"
    fi
}

# ----------------------------------------------------------
# Save state atomically.
# ----------------------------------------------------------

save_state() {
    local temporary_file="${STATE_FILE}.tmp"

    printf '%s|%s|%s\n' \
        "$BASE_THEME" \
        "$LAST_APPLIED" \
        "$LAST_LOGO_APPLIED" \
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

    if xfconf-query -c "$channel" \
        -p "$property" >/dev/null 2>&1; then

        xfconf-query -c "$channel" \
            -p "$property" -s "$value"
    else
        xfconf-query -c "$channel" \
            -p "$property" --create -t string -s "$value"
    fi
}

# ----------------------------------------------------------
# Load Whisker logo policy.
#
# auto   = synchronize BlankOn logo with Light/Dark mode
# manual = respect user's selected logo
# ----------------------------------------------------------

load_logo_config() {
    LOGO_POLICY="auto"

    if [[ -f "$LOGO_CONFIG" ]]; then
        local value

        value=$(sed -n \
            's/^[[:space:]]*LOGO_POLICY[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' \
            "$LOGO_CONFIG" | head -n 1)

        [[ -n "$value" ]] && LOGO_POLICY="$value"
    fi

    case "$LOGO_POLICY" in
        auto|manual)
            ;;
        *)
            LOGO_POLICY="auto"
            ;;
    esac
}

# ----------------------------------------------------------
# Automatically remember manual logo selection.
# ----------------------------------------------------------

remember_manual_logo() {
    local temporary_file="${LOGO_CONFIG}.tmp"

    cat > "$temporary_file" <<'EOF'
# BlankOn XFCE Whisker Logo Configuration
# Change to auto to enable automatic logo synchronization.

LOGO_POLICY="manual"
EOF

    mv "$temporary_file" "$LOGO_CONFIG"
}

# ----------------------------------------------------------
# Synchronize Whisker logo.
#
# If user changes the logo manually, detect the change
# and switch to manual policy automatically.
# ----------------------------------------------------------

sync_whisker_logo() {
    local mode="$1"
    local logo current_logo

    load_logo_config

    # Respect manual policy.
    [[ "$LOGO_POLICY" == "manual" ]] && return

    current_logo=$(xfconf-query -c "$PANEL_CHANNEL" \
        -p "$WHISKER_PROPERTY" 2>/dev/null || true)

    # First run: preserve an existing custom logo.
    if [[ -z "$LAST_LOGO_APPLIED" ]]; then
        if [[ -n "$current_logo" &&
              "$current_logo" != "$LIGHT_LOGO" &&
              "$current_logo" != "$DARK_LOGO" ]]; then

            remember_manual_logo
            return
        fi
    else
        # Detect user changing Whisker logo manually.
        if [[ "$current_logo" != "$LAST_LOGO_APPLIED" ]]; then
            remember_manual_logo
            return
        fi
    fi

    # Select BlankOn logo according to panel mode.
    if [[ "$mode" == "true" ]]; then
        logo="$DARK_LOGO"
    else
        logo="$LIGHT_LOGO"
    fi

    [[ -f "$logo" ]] || return

    if [[ "$current_logo" != "$logo" ]]; then
        if set_property "$PANEL_CHANNEL" \
            "$WHISKER_PROPERTY" "$logo"; then

            LAST_LOGO_APPLIED="$logo"
        fi
    else
        LAST_LOGO_APPLIED="$current_logo"
    fi
}

# ----------------------------------------------------------
# Apply icon theme and Whisker logo.
#
# User-selected theme is always the source of truth.
#
# Themes with variants:
#   Apply matching Light/Dark variant.
#
# Themes without variants:
#   Preserve the user's selection.
#
# Manual theme changes are detected automatically.
# ----------------------------------------------------------

apply_theme() {
    local mode current_icon target_icon

    mode=$(detect_interface_mode) || return

    current_icon=$(xfconf-query -c "$ICON_CHANNEL" \
        -p "$ICON_PROPERTY" 2>/dev/null) || return

    load_state

    # Detect new user icon theme selection.
    if [[ -z "$BASE_THEME" ||
          "$current_icon" != "$LAST_APPLIED" ]]; then

        BASE_THEME=$(resolve_base_theme "$current_icon")
    fi

    # Resolve variant from user's selected theme.
    target_icon=$(resolve_icon_variant "$BASE_THEME" "$mode")

    # Apply only if target exists.
    if theme_exists "$target_icon"; then

        if [[ "$current_icon" != "$target_icon" ]]; then

            if xfconf-query -c "$ICON_CHANNEL" \
                -p "$ICON_PROPERTY" \
                -s "$target_icon" >/dev/null 2>&1; then

                current_icon="$target_icon"
            fi
        fi
    fi

    # Record actual applied theme.
    LAST_APPLIED="$current_icon"

    # Synchronize Whisker logo independently.
    sync_whisker_logo "$mode"

    save_state
}

# ----------------------------------------------------------
# Main loop.
# ----------------------------------------------------------

while true; do
    apply_theme
    sleep 1
done
