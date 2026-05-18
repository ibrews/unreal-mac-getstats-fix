# unreal-mac-getstats-fix
#
# Build a universal (arm64 + arm64e + x86_64) interposer dylib that fixes the
# FMacPlatformMemory::GetStats() stack overflow crash in UE 5.8 on macOS 26.

PREFIX  ?= $(HOME)/.local
LIBDIR  := $(PREFIX)/lib/ue58-fix
BINDIR  := $(PREFIX)/bin
APPDIR  ?= $(HOME)/Applications
BUILD   := build
DYLIB   := $(BUILD)/ue58_macos26_fix.dylib
SRC     := src/ue58_macos26_fix.c
CFLAGS  := -dynamiclib -O2 -Wall -Wextra

.PHONY: all install install-app uninstall uninstall-app launch clean help
.DEFAULT_GOAL := all

all: $(DYLIB)

$(DYLIB): $(SRC)
	@mkdir -p $(BUILD)
	clang -arch arm64   $(CFLAGS) -o $(BUILD)/_arm64.dylib  $<
	clang -arch arm64e  $(CFLAGS) -o $(BUILD)/_arm64e.dylib $<
	clang -arch x86_64  $(CFLAGS) -o $(BUILD)/_x86_64.dylib $<
	lipo -create $(BUILD)/_arm64.dylib $(BUILD)/_arm64e.dylib $(BUILD)/_x86_64.dylib -output $@
	@rm -f $(BUILD)/_arm64.dylib $(BUILD)/_arm64e.dylib $(BUILD)/_x86_64.dylib
	@printf 'Built %s (%s)\n' "$@" "$$(lipo -info $@ | sed 's/.*: //')"

install: $(DYLIB)
	@mkdir -p $(LIBDIR) $(BINDIR)
	install -m 0755 $(DYLIB)      $(LIBDIR)/ue58_macos26_fix.dylib
	install -m 0755 scripts/ue58  $(BINDIR)/ue58
	@echo "Installed dylib  -> $(LIBDIR)/ue58_macos26_fix.dylib"
	@echo "Installed script -> $(BINDIR)/ue58"
	@echo "Run 'ue58' to launch UE 5.8 with the fix. Ensure $(BINDIR) is on PATH."

install-app: install
	@zsh scripts/create-app.sh "$(BINDIR)" "$(APPDIR)"

uninstall:
	rm -f $(LIBDIR)/ue58_macos26_fix.dylib $(BINDIR)/ue58
	-rmdir $(LIBDIR) 2>/dev/null || true
	-rm -rf "$(APPDIR)/UnrealEditor (Fixed).app" 2>/dev/null || true
	@echo "Uninstalled."

uninstall-app:
	@rm -rf "$(APPDIR)/UnrealEditor (Fixed).app"
	@echo "Removed $(APPDIR)/UnrealEditor (Fixed).app"

launch: install
	exec $(BINDIR)/ue58

clean:
	rm -rf $(BUILD)

help:
	@echo "Targets:"
	@echo "  make              Build the universal dylib in ./$(BUILD)/"
	@echo "  make install      Install dylib + 'ue58' wrapper into \$$PREFIX (default: ~/.local)"
	@echo "  make install-app  install + create ~/Applications/UnrealEditor (Fixed).app"
	@echo "  make launch       install + launch UE 5.8 with the fix"
	@echo "  make uninstall    Remove all installed files (dylib, script, .app)"
	@echo "  make uninstall-app  Remove only the .app bundle"
	@echo "  make clean        Remove build artifacts"
