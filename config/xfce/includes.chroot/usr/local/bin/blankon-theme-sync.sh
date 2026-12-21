#!/bin/bash

set -u

CHANNEL="xfce4-panel"
PROPERTY="/panels/dark-mode"

LIGHT_ICON="Papirus-Light"
DARK_ICON="Papirus-Dark"

WHISKER_PLUGIN="plugin-1"

LIGHT_LOGO="/usr/share/pixmaps/blankon-logo-text-black-bg-white-mono.svg"
DARK_LOGO="/usr/share/pixmaps/blankon-logo-text-white-bg-black-mono.svg"

apply_theme() {
    local mode
    local icon
    local logo

    mode=$(xfconf-query -c "$CHANNEL" -p "$PROPERTY" 2>/dev/null) || return

    if [[ "$mode" == "true" ]]; then
        icon="$DARK_ICON"
        logo="$DARK_LOGO"
    else
        icon="$LIGHT_ICON"
        logo="$LIGHT_LOGO"
    fi

    # Apply icon theme
    xfconf-query -c xsettings \
        -p /Net/IconThemeName \
        -s "$icon"

    # Apply Whisker Menu logo
    if [[ -f "$logo" ]]; then
        xfconf-query -c "$CHANNEL" \
            -p "/plugins/$WHISKER_PLUGIN/button-icon" \
            -s "$logo"
    fi
}

# Apply current theme immediately
apply_theme

# Monitor Dark Mode changes
xfconf-query -c "$CHANNEL" -p "$PROPERTY" --monitor |
while IFS= read -r _; do
    apply_theme
done
