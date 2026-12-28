#!/bin/sh
# Looks at the archive of the library alone, made from the files as they are, those that are not committed too: what it
# holds, what Archive/make.sh refuses, and that it builds with no warning, by itself and in an app that takes it in the
# ways that the guide in it says. It ends with "check.sh: PASS", or with another code than 0.
set -eu
unset CDPATH

root=$(cd "$(dirname "$0")/.." && pwd)
work=$root/.build/archive-check
rm -rf "$work"
mkdir -p "$work"

fail() {
    echo "check.sh: FAIL: $*"
    exit 1
}

# A tree of the files as they are, through an index of its own: the one of the repository stays as it is.
export GIT_INDEX_FILE="$work/index"
git -C "$root" read-tree HEAD
git -C "$root" add -A
tree=$(git -C "$root" write-tree)
# Two more, each with one thing that is to be refused.
git -C "$root" rm --quiet --cached Archive/Package.swift
tree_without_manifest=$(git -C "$root" write-tree)
git -C "$root" read-tree "$tree"
blob=$(echo "Not part of the library." | git -C "$root" hash-object -w --stdin)
git -C "$root" update-index --add --cacheinfo "100644,$blob,Sources/LazyReorder/Notes.txt"
tree_with_other_file=$(git -C "$root" write-tree)
unset GIT_INDEX_FILE

make=$root/Archive/make.sh
TZ=America/New_York "$make" --tree "$tree" 0.0.0 "$work/archive" >/dev/null
archive=$work/archive/LazyReorder-0.0.0.zip

# Nothing in it but the library, its manifest and the license.
expected=$({
    echo LazyReorder/LICENSE
    echo LazyReorder/Package.swift
    echo LazyReorder/Sources/LazyReorder/README.md
    for file in "$root"/Sources/LazyReorder/*.swift; do echo "LazyReorder/Sources/LazyReorder/${file##*/}"; done
} | LC_ALL=C sort)
actual=$(unzip -Z1 "$archive" | grep -v '/$' | LC_ALL=C sort)
[ "$expected" = "$actual" ] || fail "the archive holds: $actual"

mkdir "$work/app"
unzip -q "$archive" -d "$work/app"
package=$work/app/LazyReorder
cmp "$package/Package.swift" "$root/Archive/Package.swift" || fail "the manifest is not that of Archive/"
cmp "$package/LICENSE" "$root/LICENSE" || fail "the license is another one"
diff -r -x .DS_Store "$package/Sources/LazyReorder" "$root/Sources/LazyReorder" || fail "the library is not as it is here"

TZ=Asia/Bangkok "$make" --tree "$tree" 0.0.0 "$work/again" >/dev/null
cmp "$archive" "$work/again/LazyReorder-0.0.0.zip" || fail "other bytes in another time zone"

# $1: what the message has to say. The rest goes to make.sh, which is to end with 2 and to leave no file.
refused() {
    said=$1
    shift
    rm -rf "$work/refused"
    code=0
    message=$("$make" "$@" "$work/refused" 2>&1) || code=$?
    [ "$code" = 2 ] || fail "make.sh $* ended with $code: $message"
    case $message in *"$said"*) ;; *) fail "make.sh $* said: $message" ;; esac
    [ -z "$(ls -A "$work/refused" 2>/dev/null)" ] || fail "make.sh $* left a file"
}
refused "is no tag" 0.0.0-never-tagged
refused "is no tag" main
refused "has no Archive/Package.swift" --tree "$tree_without_manifest" 0.0.0
refused "Sources/LazyReorder/Notes.txt" --tree "$tree_with_other_file" 0.0.0

# An archive that is there is never written over.
code=0
message=$("$make" --tree "$tree" 0.0.0 "$work/archive" 2>&1) || code=$?
[ "$code" = 2 ] || fail "make.sh over an archive ended with $code: $message"
cmp "$archive" "$work/again/LazyReorder-0.0.0.zip" || fail "make.sh wrote over an archive"
[ "$(ls -A "$work/archive")" = LazyReorder-0.0.0.zip ] || fail "make.sh left a file beside the archive"
echo "check.sh: the archive holds the library alone, and make.sh refuses what it is to refuse"

# $1: what is built. The rest goes to swift build. A warning fails.
build() {
    what=$1
    shift
    if ! swift build "$@" >"$work/build.log" 2>&1; then
        grep -E 'error:|warning:' "$work/build.log" || tail -n 20 "$work/build.log"
        fail "$what does not build"
    fi
    if grep 'warning:' "$work/build.log"; then fail "$what builds with a warning"; fi
    echo "check.sh: $what builds with no warning"
}

# Only a build of the package itself tells of a file in it that is not handled.
build "the package of the archive by itself" --package-path "$package"

# An app as the guide in the archive says to make it: one target depends on the package, two have the folder copied in.
guide=$package/Sources/LazyReorder/README.md
# The code block of the guide that begins with $1.
block() {
    awk -v first="$1" '
        /^```/ { if (taken) exit; inside = !inside; start = inside; next }
        start { start = 0; taken = index($0, first) == 1 }
        taken
    ' "$guide"
}
dependency=$(block '.package(path:')
product=$(grep -o '`\.product([^`]*)`' "$guide" | tr -d '`')
settings=$(block 'exclude:')
example=$(block 'import LazyReorder')
[ -n "$dependency" ] && [ -n "$product" ] && [ -n "$settings" ] && [ -n "$example" ] \
    || fail "the guide lost one of: the two lines for the package, the settings of a copy, the shortest example"

# What a new project of Xcode turns on, beside Swift 5 mode.
new_project='.swiftLanguageMode(.v5), .enableUpcomingFeature("DisableOutwardActorInference"),
    .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"), .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InferSendableFromCaptures"), .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("MemberImportVisibility")'

cat >"$work/app/Package.swift" <<EOF
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "App",
    platforms: [.macOS(.v26)],
    dependencies: [$dependency],
    targets: [
        .executableTarget(name: "Depends", dependencies: [$product]),
        .executableTarget(name: "CopiedSwift6", $settings),
        .executableTarget(name: "CopiedSwift5", ${settings%]}, $new_project]),
    ]
)
EOF
for target in Depends CopiedSwift6 CopiedSwift5; do
    mkdir -p "$work/app/Sources/$target"
    printf '%s\n' "$example" >"$work/app/Sources/$target/Example.swift"
    printf '%s\n' "import SwiftUI" "" "@main struct ${target}App: App {" \
        "    var body: some Scene { WindowGroup { ItemList() } }" "}" >"$work/app/Sources/$target/App.swift"
done
for target in CopiedSwift6 CopiedSwift5; do
    # A copy is part of the app, so there is nothing to import.
    printf '%s\n' "$example" | grep -vx 'import LazyReorder' >"$work/app/Sources/$target/Example.swift"
    cp -R "$package/Sources/LazyReorder" "$work/app/Sources/$target/LazyReorder"
done

build "an app with the archive, in debug" --package-path "$work/app"
build "an app with the archive, for release" --package-path "$work/app" -c release

echo "check.sh: PASS"
