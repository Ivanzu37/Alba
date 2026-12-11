#!/bin/zsh
# Builds Alba and packs dist/Alba.dmg: the app, a link to Applications and Léeme.txt.
# Signed with the same certificate as the app. Not notarized: the first open
# needs "Abrir igualmente" in Privacy & Security, as Léeme.txt explains.
set -euo pipefail
here=${0:A:h:h}
"$here/build.sh"

identity="${SIGN_IDENTITY:-}"
# The "Alba" certificate (self-signed, no personal data) signs releases; an
# Apple Development certificate would publish its owner's Apple ID inside every download.
if [[ -z "$identity" ]] && security find-certificate -c Alba >/dev/null 2>&1; then
  identity=Alba
fi
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$HOME/Applications/Alba.app" "$stage/Alba.app"
ln -s /Applications "$stage/Aplicaciones"
cp "$here/tools/dmg/Léeme.txt" "$stage/"

dmg="$here/dist/Alba.dmg"
mkdir -p "$here/dist"
rm -f "$dmg"
hdiutil create -quiet -volname Alba -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg"
[[ -n "$identity" ]] && codesign --force --sign "$identity" "$dmg"
hdiutil verify -quiet "$dmg"
echo "created $dmg ($(du -h "$dmg" | cut -f1))"
