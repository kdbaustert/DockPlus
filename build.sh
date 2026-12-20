#!/bin/bash
# Builds DockPlus.app. Pass --install to copy it into /Applications and launch it.
#
# Environment (release.sh sets the first two):
#   RELEASE=1          keep the update feed in Info.plist, as --install does; any other build has
#                      the feed removed, so it never updates itself out from under its developer
#   VERSION, BUILD     stamp CFBundleShortVersionString / CFBundleVersion into the built bundle
#   CODESIGN_IDENTITY  signing identity; "DockPlus Local" when unset, ad-hoc when that is absent
set -euo pipefail

cd "$(dirname "$0")"
APP="build/DockPlus.app"

# A release is universal: macOS 26 still runs on some Intel Macs. A local build stays native, at
# half the compile time.
ARCH_ARGS=()
if [[ "${RELEASE:-0}" == "1" ]]; then
    ARCH_ARGS=(--arch arm64 --arch x86_64)
fi
echo "==> Compiling"
# ${a[@]+...}: macOS ships bash 3.2, where an empty array under `set -u` is an error.
swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}
BIN="$(swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} --show-bin-path)/DockPlus"

echo "==> Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DockPlus"
if [[ "${RELEASE:-0}" == "1" ]]; then
    ARCHS="$(lipo -archs "$APP/Contents/MacOS/DockPlus")"
    if [[ " $ARCHS " != *" arm64 "* || " $ARCHS " != *" x86_64 "* ]]; then
        echo "==> ERROR: the release binary is '$ARCHS', not universal (arm64 and x86_64)" >&2
        exit 1
    fi
fi
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Xcode runs this tool for an app target and SwiftPM never does. Without its output in Resources,
# macOS doesn't know the actions in DockIntents.swift exist. It reads the constants the compiler
# leaves beside the object files, which SwiftPM's older build system (plain builds before Xcode 27)
# doesn't write, so that build goes without its actions.
# The target's folder is DockPlus-p.build from Xcode 27 and DockPlus.build from Xcode 26.
TARGETS="$(dirname "$BIN")/../../Intermediates.noindex/DockPlus.build/Release"
CONST_VALUES="$(find "$TARGETS" -path '*/Objects-normal/arm64/*.swiftconstvalues' 2>/dev/null || true)"
if [[ -n "$CONST_VALUES" ]]; then
    # A real file: the tool can't open the /dev/fd path of a <(...).
    echo "$CONST_VALUES" > build/const-values.txt
    echo "==> Extracting the Shortcuts actions"
    xcrun appintentsmetadataprocessor \
        --output "$APP/Contents/Resources" \
        --module-name DockPlus \
        --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" \
        --sdk-root "$(xcrun --sdk macosx --show-sdk-path)" \
        --xcode-version "$(xcodebuild -version | awk '/Build version/ { print $3 }')" \
        --platform-family macOS --deployment-target 26.0 --target-triple arm64-apple-macos26.0 \
        --source-file-list "$(dirname "$CONST_VALUES")/DockPlus.SwiftFileList" \
        --swift-const-vals-list build/const-values.txt
    rm build/const-values.txt
    # It exits 0 when it finds nothing to extract.
    if [[ ! -d "$APP/Contents/Resources/Metadata.appintents" ]]; then
        echo "==> ERROR: no Shortcuts actions were extracted" >&2
        exit 1
    fi
else
    echo "==> WARNING: no .swiftconstvalues from this toolchain; the Shortcuts actions are left out" >&2
fi

# SwiftPM links Sparkle.framework but does nothing to put it inside a bundle assembled by hand, so
# without these steps the app launches and dies on its first Sparkle call with dyld's "Library not
# loaded". Copy the macOS slice in, point an rpath at it, and sign it before the app (below).
SPARKLE_XC="$(find .build/artifacts -type d -name 'Sparkle.xcframework' -print -quit)"
if [[ -z "$SPARKLE_XC" ]]; then
    echo "==> ERROR: Sparkle.xcframework not found — run 'swift package resolve' first" >&2
    exit 1
fi
SPARKLE_FW="$(find "$SPARKLE_XC" -maxdepth 2 -type d -name 'Sparkle.framework' -path '*macos*' -print -quit)"
echo "==> Embedding Sparkle"
mkdir -p "$APP/Contents/Frameworks"
# -R keeps the version symlinks a framework is made of; the signature fails without them.
cp -R "$SPARKLE_FW" "$APP/Contents/Frameworks/"
# Only when missing: -add_rpath refuses a duplicate. grep without -q reads otool to the end, since
# under pipefail an early exit would fail the pipeline.
if ! otool -l "$APP/Contents/MacOS/DockPlus" | grep -F -- '@executable_path/../Frameworks' >/dev/null; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/DockPlus"
fi

if [[ -n "${VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
fi
if [[ -n "${BUILD:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
fi
# The tracked Info.plist carries the release feed. A plain build must not follow it: it would see
# the published version as newer than the working tree and replace the build being tested.
# --install keeps the feed, so the copy in /Applications updates like a release does.
if [[ "${RELEASE:-0}" != "1" && "${1:-}" != "--install" ]]; then
    /usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$APP/Contents/Info.plist" 2>/dev/null || true
fi

# Signed with a stable identity when one is present — the app's own local certificate by default.
# macOS keys the Accessibility permission (which restoring minimized windows needs) to the app's
# designated requirement: with the same certificate every time it stays put and the permission
# survives a rebuild. Ad-hoc signing has no certificate, so the requirement falls back to the code
# hash, which changes every build.
IDENTITY="${CODESIGN_IDENTITY:-DockPlus Local}"
# No `grep -q`: under pipefail an early exit can SIGPIPE `security` and fail a build that has the
# identity over to the ad-hoc branch. No `-v`: it lists only trusted identities, and a self-signed
# one is untrusted on a CI runner, where nothing ran add-trusted-cert — codesign signs with it all
# the same, which release.yml relies on.
if security find-identity -p codesigning | grep -F -- "$IDENTITY" >/dev/null; then
    echo "==> Signing as \"$IDENTITY\""
    SIGN_AS="$IDENTITY"
else
    echo "==> Signing (ad-hoc — \"$IDENTITY\" not found; Accessibility resets on each build)"
    SIGN_AS="-"
fi
# Inside out, because an outer signature seals the inner ones: first the bare helper executables in
# Sparkle (Autoupdate), then its bundles deepest first (XPC services, Updater.app, the framework),
# then the app. Signed the other way round, the bundle passes a plain verify and fails --deep.
while IFS= read -r item; do
    codesign --force --sign "$SIGN_AS" "$item"
done < <(find "$APP/Contents/Frameworks" -type f -perm -u+x ! -path '*/Contents/MacOS/*' \
    -exec sh -c 'file -b "$1" | grep -q "Mach-O.*executable"' _ {} \; -print)
while IFS= read -r item; do
    codesign --force --sign "$SIGN_AS" "$item"
done < <(find "$APP/Contents/Frameworks" -depth \( -name '*.app' -o -name '*.xpc' -o -name '*.framework' \) ! -type l -print)
codesign --force --sign "$SIGN_AS" "$APP"
codesign --verify --deep --strict "$APP"

echo "==> Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    echo "==> Installing to /Applications"
    # Copied beside the old copy first, so a failed copy leaves it installed; only the rename below
    # runs with no app in place. Not named *.app, so nothing registers the half-copied bundle. And
    # before DockPlus is stopped: a copy that failed after the kill (disk full, no write access) left
    # the old copy installed but not running, and the macOS Dock hidden — no dock at all.
    STAGED="/Applications/.DockPlus-installing"
    rm -rf "$STAGED"
    cp -R "$APP" "$STAGED"
    # SIGUSR1, not `quit app` or SIGTERM: both of those restore the macOS Dock, and the relaunch
    # below would hide it again — two Dock restarts per install. On SIGUSR1 DockPlus exits leaving
    # the Dock hidden and its saved originals in place, and the new copy finds nothing to change.
    pkill -USR1 -x DockPlus 2>/dev/null || true
    for _ in $(seq 1 30); do
        pgrep -x DockPlus >/dev/null 2>&1 || break
        sleep 0.1
    done
    pkill -9 -x DockPlus 2>/dev/null || true
    rm -rf /Applications/DockPlus.app
    mv "$STAGED" /Applications/DockPlus.app
    open /Applications/DockPlus.app
    echo "==> Launched."
fi
