#!/usr/bin/env bash

CONFIG_FILE="$HOME/.config/caelestia/shell.json"

mkdir -p "$(dirname "$CONFIG_FILE")"
[[ -s "$CONFIG_FILE" ]] || echo '{}' >"$CONFIG_FILE"
if ! updated=$(jq '.background.wallpaperFillMode = 2' "$CONFIG_FILE") || ! printf '%s\n' "$updated" >"$CONFIG_FILE.tmp" || ! mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"; then
    echo "StartupTasks: Could not set wallpaperFillMode in $CONFIG_FILE" >&2
    exit 1
fi

echo "StartupTasks: Set Caelestia wallpaperFillMode to 2"

exit 0
