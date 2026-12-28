#!/bin/sh
# Makes the archive of the library alone, as it is at a tag: LazyReorder-<version>.zip, which holds Sources/LazyReorder,
# Archive/Package.swift as its Package.swift, and the license. It reads the tag only, never the files as they are.
#
#     Archive/make.sh <version> [folder]                  the tag <version>, into .build/ or into the folder
#     Archive/make.sh --tree <tree> <version> [folder]    for Archive/check.sh only: files that have no tag
#
# It ends with code 2 when it made no archive.
set -eu
unset CDPATH
# A zip holds the local time: without this, one tag gives other bytes in another time zone.
export TZ=UTC

fail() {
    echo "make.sh: $*" >&2
    exit 2
}

root=$(cd "$(dirname "$0")/.." && pwd)

tree=
time_of_files=
if [ "${1-}" = --tree ]; then
    [ $# -ge 2 ] || fail "no tree given"
    tree=$2
    # A tree has no time of its own, as a tag has.
    time_of_files=--mtime=2000-01-01T00:00:00Z
    shift 2
fi
[ $# -ge 1 ] && [ $# -le 2 ] || fail "usage: Archive/make.sh <version> [folder]"
version=$1
folder=${2:-$root/.build}
case $version in */*) fail "$version has a slash, so it can't name a file" ;; esac

if [ -z "$tree" ]; then
    git -C "$root" show-ref --verify --quiet "refs/tags/$version" || fail "$version is no tag"
    tree=refs/tags/$version
fi
git -C "$root" cat-file -e "$tree:Archive/Package.swift" 2>/dev/null \
    || fail "$version has no Archive/Package.swift: it is from before the library could be taken alone"

mkdir -p "$folder"
folder=$(cd "$folder" && pwd)
archive=$folder/LazyReorder-$version.zip
[ ! -e "$archive" ] || fail "$archive is there already, and an archive that was given out never changes"
unfinished=$folder/.LazyReorder-$version.$$.zip
trap 'rm -f "$unfinished"' EXIT

# The "x" keeps the last line break, which $(...) would cut off.
manifest=$(git -C "$root" show "$tree:Archive/Package.swift" && echo x)
# The folder has no version in its name: a package that is taken by its path goes by the name of its folder.
git -C "$root" archive --format=zip ${time_of_files:+"$time_of_files"} --prefix=LazyReorder/ \
    --add-virtual-file="LazyReorder/Package.swift:${manifest%x}" --output="$unfinished" "$tree" Sources/LazyReorder LICENSE \
    || fail "git made no archive of $version"

names=$(unzip -Z1 "$unfinished")
others=$(printf '%s\n' "$names" | grep -v '/$' \
    | grep -vxE 'LazyReorder/(Package\.swift|LICENSE|Sources/LazyReorder/(README\.md|[^/]*\.swift))' || true)
[ -z "$others" ] || fail "no archive was made, as this is no part of the library: $others"

mv "$unfinished" "$archive"
echo "$archive"
