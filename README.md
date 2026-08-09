# unreal-mac-getstats-fix

Runtime workaround for the **Unreal Editor stack-buffer-overflow crash on macOS 26 (Tahoe)** that affects UE 5.6.1, 5.7, and 5.8 — every launch, every project, before the editor window even appears. No source rebuild required; this ships as a 30-line `DYLD_INSERT_LIBRARIES` shim.

## The crash

```
Application Specific Information: stack buffer overflow
Thread 7 Crashed:: GameThread
0  libsystem_kernel.dylib    __pthread_kill
1  libsystem_pthread.dylib   pthread_kill
2  libsystem_c.dylib         __abort
3  libsystem_c.dylib         __stack_chk_fail
4  libUnrealEditor-Core.dylib  FMacPlatformMemory::GetStats() + 736
```

UE passes `sizeof(struct)` (a **byte** count, ~76) as the `count` argument to `host_statistics64()` and `task_info()`. The Mach API expects the count in units of `integer_t` (4 bytes), not bytes. macOS 26's kernel writes closer to the caller-claimed capacity than older kernels did, overrunning the stack buffer and tripping the canary. Same bug, same fix as upstream commit [`c514b9e6fb`](https://github.com/EpicGames/UnrealEngine/commit/c514b9e6fb) (Jira `UE-379473`), backported here as a runtime interposer because the binary Launcher build can't be patched in place.

## Install & launch

Requires the Xcode command-line tools (`clang`) and a UE 5.8 install from the Epic Games Launcher.

```sh
git clone https://github.com/ibrews/unreal-mac-getstats-fix.git
cd unreal-mac-getstats-fix
make install   # builds universal dylib + installs 'ue58' wrapper to ~/.local
ue58           # launches UE 5.8 with the fix applied
```

If `~/.local/bin` isn't on your PATH, add it (`export PATH="$HOME/.local/bin:$PATH"`), or invoke the wrapper directly: `~/.local/bin/ue58`.

To target a different UE install, set `UE58_BIN` before running `ue58`.

## Dock & Finder shortcut (optional)

If you'd rather launch from the Dock, Spotlight, or Finder than from a terminal:

```sh
make install-app
```

This creates `~/Applications/UnrealEditor (Fixed).app`. You can drag it to your Dock, launch it from Spotlight, or right-click any `.uproject` → **Open With → UnrealEditor (Fixed)**.

**What to expect on first launch:**

1. macOS may show a Gatekeeper warning ("cannot be opened because it is from an unidentified developer"). Right-click the `.app` → **Open** to bypass it once, or clear the flag permanently:
   ```sh
   xattr -d com.apple.quarantine ~/Applications/"UnrealEditor (Fixed).app"
   ```
2. The `.app` icon bounces briefly in the Dock, then stops — the wrapper exits as soon as it hands off to UE. This is expected.
3. UE launches and loads under its own Dock icon. First load takes **1–5 minutes** (longer if shaders need to compile). Subsequent launches are faster.

To remove just the `.app`: `make uninstall-app`. Running `make uninstall` removes everything (dylib, script, and the `.app`).

## Things to Try

Work through these in order. Each step has a clear success condition.

1. **Build and install.**
   ```sh
   make install
   ```
   **Success:** both files exist and the wrapper runs without errors:
   ```sh
   ls ~/.local/lib/ue58-fix/ue58_macos26_fix.dylib ~/.local/bin/ue58
   ~/.local/bin/ue58 --version 2>&1 | head -1
   ```
   The `--version` call will likely error ("no project specified") — that's fine. What matters is it doesn't say "missing interposer."

2. **Create the Dock shortcut.**
   ```sh
   make install-app
   ```
   **Success:** the app exists in `~/Applications`:
   ```sh
   ls ~/Applications/"UnrealEditor (Fixed).app"
   ```
   On first open, right-click → **Open** to clear the Gatekeeper warning.

3. **Launch the editor and confirm it doesn't crash.**

   Via the `.app`: double-click `UnrealEditor (Fixed).app` in Finder or Spotlight.

   Via the terminal:
   ```sh
   ue58
   ```

   **Success:** the UE project browser window appears (allow **1–5 minutes** on first launch). Without the fix, UE crashes at ~3 seconds with `SIGABRT` and writes a `.ips` crash report to `~/Library/Logs/DiagnosticReports/`.

4. **Verify the interposer is actually hooked.**

   While UE is launching, run this in a second terminal:
   ```sh
   DYLD_PRINT_INTERPOSING=1 ue58 2>&1 | grep -i "host_statistics64\|task_info" | head
   ```
   **Success:** dyld prints lines like:
   ```
   dyld[…]: interpose: …fix_host_statistics64… -> …host_statistics64…
   dyld[…]: interpose: …fix_task_info… -> …task_info…
   ```
   If those lines appear, the syscall replacements are active.

5. **Open a specific project.**
   ```sh
   ue58 ~/Documents/Unreal\ Projects/MyProject/MyProject.uproject
   ```
   Or right-click the `.uproject` in Finder → **Open With → UnrealEditor (Fixed)**.

   **Success:** the project loads directly into the editor without the project browser.

6. **Uninstall when Epic ships the hotfix.**
   ```sh
   make uninstall
   ```
   **Success:** `ue58` and the `.app` are gone; UE launches normally via the Launcher.

## How it works

Two functions are interposed using dyld's `__DATA,__interpose` mechanism — `host_statistics64` and `task_info`. The replacements check if the caller's `count` argument exceeds the relevant `*_COUNT` macro (the symptom of UE's bytes-vs-ints bug). When it does, the count is divided by `sizeof(integer_t)` to convert it back to an integer count before forwarding to the real syscall. The kernel then writes the correct number of bytes, the stack buffer doesn't overflow, and the canary stays intact. Callers that pass a correct count are not modified.

Net effect on the UE process is observationally identical to the upstream source fix.

## Requirements

- **macOS 26.x** (Tahoe). The fix is harmless on older macOS — interposition just no-ops because the count is already small.
- **UE 5.8 installed via the Epic Games Launcher** (the Launcher build is ad-hoc signed without hardened runtime, which is what lets `DYLD_INSERT_LIBRARIES` work). Source builds you sign with hardened runtime + library validation will reject the injection — for those, patch the source directly with commit [`c514b9e6fb`](https://github.com/EpicGames/UnrealEngine/commit/c514b9e6fb).
- **SIP disabled** is *not* required for third-party UE binaries, but is required if you ever want to inject into Apple-signed binaries.
- **Xcode command-line tools** for `clang` and `lipo`.

## When to stop using this

Use this until Epic ships a 5.8.x Launcher hotfix that includes commit `c514b9e6fb`. Once the patched Launcher build is available, run `make uninstall` and launch UE the normal way. Watch the [UE forums thread](https://forums.unrealengine.com/t/unreal-engine-5-6-1-also-5-8-will-not-work-on-macos-26-0-xcode-26-0/2681509) and Epic's release notes.

This is a workaround, not a long-term solution. It is not affiliated with or endorsed by Epic Games.

## References

- Upstream fix commit: <https://github.com/EpicGames/UnrealEngine/commit/c514b9e6fb>
- Jira: `UE-379473`
- UE forum thread (initial report): <https://forums.unrealengine.com/t/unreal-engine-5-6-1-also-5-8-will-not-work-on-macos-26-0-xcode-26-0/2681509>
- Apple Mach API reference (`host_statistics64`, `task_info`): <https://developer.apple.com/documentation/kernel/mach>

## License

[MIT](LICENSE).

## Support

If you like seeing this kind of thing get built and shared, [donations are always welcome](https://www.alexcoulombepresents.com/support) — they buy hardware, render time, and the freedom to keep giving most of this away.
