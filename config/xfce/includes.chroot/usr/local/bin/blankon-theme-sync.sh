#!/bin/bash

set -u

CHANNEL="xfce4-panel"
PROPERTY="/panels/dark-mode"

LIGHT_ICON="Papirus-Light"
DARK_ICON="Papirus-Dark"

apply_icon_theme() {
    local mode

    mode=$(xfconf-query -c "$CHANNEL" -p "$PROPERTY" 2>/dev/null) || return

    if [[ "$mode" == "true" ]]; then
        xfconf-query -c xsettings \
            -p /Net/IconThemeName \
            -s "$DARK_ICON"
    else
        xfconf-query -c xsettings \
            -p /Net/IconThemeName \
            -s "$LIGHT_ICON"
    fi
}

apply_icon_theme

xfconf-query -c "$CHANNEL" -p "$PROPERTY" --monitor |
while IFS= read -r _; do
    apply_icon_theme
done
