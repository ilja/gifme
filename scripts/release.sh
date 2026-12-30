#!/bin/sh
# Releases Gifme: a new version, checked and built, on GitHub and in the Homebrew tap.
#
#     scripts/release.sh [patch|minor|major|X.Y.Z]
set -eu
cd "$(dirname "$0")/.."

step=${1:-patch}
repo=ilja/gifme
tap=ilja/homebrew-tap

fail() { echo "release: $1" >&2; exit 1; }

[ "$(git branch --show-current)" = main ] || fail "not on main"
[ -z "$(git status --porcelain)" ] || fail "there are changes that are not committed"
git fetch -q --tags origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main is not the same as on GitHub"

now=$(sed -n 's/^ *version: "\(.*\)".*/\1/p' package.blood)
major=${now%%.*}
patch=${now##*.}
minor=${now#*.}
minor=${minor%.*}
case $step in
    major) version=$((major + 1)).0.0 ;;
    minor) version=$major.$((minor + 1)).0 ;;
    patch) version=$major.$minor.$((patch + 1)) ;;
    *) version=$step ;;
esac
echo "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || fail "$step is not patch, minor, major or a version such as 1.2.3"
tag=v$version
if git rev-parse -q --verify "refs/tags/$tag" > /dev/null; then fail "$tag is there already"; fi

echo "Gifme $now -> $version"
# Until the commit, a failure leaves the version as it was.
trap 'git checkout -q -- package.blood' EXIT
sed -i '' "s/^\( *version: \)\"$now\"/\1\"$version\"/" package.blood
just qa
just app
zip=target/Gifme-$version.zip
rm -f "$zip"
ditto -c -k --keepParent target/Gifme.app "$zip"
sha=$(shasum -a 256 "$zip" | cut -d ' ' -f 1)

[ -z "$(git status --porcelain)" ] || git commit -qam "Release $version"
trap - EXIT
git tag -a "$tag" -m "Gifme $version"
git push -q origin main "$tag"
gh release create "$tag" "$zip" --repo "$repo" --title "Gifme $version" --generate-notes

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
gh repo clone "$tap" "$work" -- -q
sed -i '' -e "s/^  version \".*\"/  version \"$version\"/" -e "s/^  sha256 \".*\"/  sha256 \"$sha\"/" "$work/Casks/gifme.rb"
git -C "$work" commit -qam "gifme $version"
git -C "$work" push -q
echo "Released $version. To update here: brew update && brew upgrade --cask gifme"
