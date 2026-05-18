#!/bin/zsh
# Create a minimal shell-script .app wrapper so users can launch UE 5.8
# with the fix from the Dock, Spotlight, or Finder.
#
# Usage: scripts/create-app.sh [BINDIR] [APPDIR]
#   BINDIR  directory where 'ue58' is installed (default: ~/.local/bin)
#   APPDIR  where to create the .app bundle    (default: ~/Applications)
#
# Called by `make install-app`.
set -e

BINDIR="${1:-$HOME/.local/bin}"
APPDIR="${2:-$HOME/Applications}"
APP="$APPDIR/UnrealEditor (Fixed).app"

[[ -x "$BINDIR/ue58" ]] || {
  echo "create-app: ue58 not found at $BINDIR/ue58" >&2
  echo "create-app: run 'make install' first" >&2
  exit 1
}

mkdir -p "$APP/Contents/MacOS"

# Info.plist — minimal but enough for Finder, Dock, and Open With
cat > "$APP/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>UnrealEditor Fixed</string>
	<key>CFBundleIdentifier</key>
	<string>com.ibrews.unrealed-fixed</string>
	<key>CFBundleName</key>
	<string>UnrealEditor (Fixed)</string>
	<key>CFBundleDisplayName</key>
	<string>UnrealEditor (Fixed)</string>
	<key>CFBundleVersion</key>
	<string>1.0</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>LSMinimumSystemVersion</key>
	<string>26.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeExtensions</key>
			<array>
				<string>uproject</string>
			</array>
			<key>CFBundleTypeRole</key>
			<string>Editor</string>
			<key>LSIsAppleDefaultForType</key>
			<false/>
		</dict>
	</array>
</dict>
</plist>
PLIST

# Launcher executable — runs ue58 as a detached child and exits immediately.
# This stops the Dock bounce: our bundle's process ends, UE runs independently.
# exec would replace our process (keeping the Dock bounce alive indefinitely
# since macOS waits for com.ibrews.unrealed-fixed to create a window).
cat > "$APP/Contents/MacOS/UnrealEditor Fixed" << SCRIPT
#!/bin/zsh
"$BINDIR/ue58" "\$@" &
disown
SCRIPT

chmod 0755 "$APP/Contents/MacOS/UnrealEditor Fixed"

# Notify Launch Services so Finder "Open With" picks it up immediately
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
[[ -x "$LSREG" ]] && "$LSREG" -f "$APP" 2>/dev/null || true

printf '\nCreated: %s\n\n' "$APP"
printf '  • Double-click it in Finder\n'
printf '  • Drag it to your Dock\n'
printf '  • Spotlight → "UnrealEditor (Fixed)"\n'
printf '  • Right-click a .uproject → Open With → UnrealEditor (Fixed)\n\n'
printf 'To remove: make uninstall-app\n'
