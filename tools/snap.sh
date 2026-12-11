#!/bin/zsh
# Renders the wallpaper (plain, with widget boxes, with the longest date) and the
# Settings window in light and dark to /tmp/Alba-shots, then quits.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.ivanzu.alba.savedState /tmp/Alba-shots
APP_SNAPSHOT=/tmp/Alba-shots ~/Applications/Alba.app/Contents/MacOS/Alba "$@"
