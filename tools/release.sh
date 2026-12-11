#!/bin/zsh
# Publishes a new version of Alba on GitHub.
# Usage: tools/release.sh 1.1 "Qué hay de nuevo"
# Sets the version, builds Alba.dmg and Alba.zip, commits, tags vX.Y, pushes,
# and creates the GitHub release. Copies of Alba already installed find it
# through "Buscar actualizaciones" and install Alba.zip.
set -euo pipefail
here=${0:A:h:h}
version=${1:?usage: tools/release.sh <version> "<notes>"}
notes=${2:-"Alba $version"}
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "version must look like 1.2 or 1.2.3"; exit 1; }
cd "$here"
[[ -z "$(git status --porcelain)" ]] || { echo "commit or stash your changes first"; exit 1; }
git rev-parse "v$version" >/dev/null 2>&1 && { echo "v$version already exists"; exit 1; }

sed -i '' -E "s|(<key>CFBundleShortVersionString</key><string>)[^<]*(</string>)|\1$version\2|" Info.plist.in
tools/make_dmg.sh
rm -f dist/Alba.zip
ditto -c -k --keepParent "$HOME/Applications/Alba.app" dist/Alba.zip

git add Info.plist.in
git diff --cached --quiet || git commit -qm "Versión $version"
git tag -a "v$version" -m "Alba $version"
git push -q origin HEAD --follow-tags
gh release create "v$version" dist/Alba.dmg dist/Alba.zip --title "Alba $version" --notes "$notes"
echo "released v$version"
