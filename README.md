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

This creates `~/Applications/UnrealEditor (Fixed).app` — a minimal shell-script app bundle that delegates to the `ue58` wrapper. After it runs you can:

- **Drag it to your Dock** for one-click access
- **Spotlight** → type "UnrealEditor" → pick "UnrealEditor (Fixed)"
- **Right-click any `.uproject` → Open With → UnrealEditor (Fixed)**

To remove just the `.app` bundle: `make uninstall-app`. Running `make uninstall` removes everything (dylib, script, and the `.app`).

> **Note:** The `.app` is a plain shell-script bundle — macOS may show a Gatekeeper warning on first launch. Right-click → Open to bypass it, or run `xattr -d com.apple.quarantine ~/Applications/"UnrealEditor (Fixed).app"` to clear the flag permanently.

## Things to Try

1. **Build and install in one step.**
   ```sh
   make install
   ```
   Produces a universal (arm64 + arm64e + x86_64) dylib at `~/.local/lib/ue58-fix/ue58_macos26_fix.dylib` and a `ue58` launcher at `~/.local/bin/ue58`. Should take under 5 seconds.

2. **Create the Dock shortcut.**
   ```sh
   make install-app
   ```
   Creates `~/Applications/UnrealEditor (Fixed).app`. Drag it to your Dock or launch it from Spotlight — no terminal needed afterward.

3. **Launch UE 5.8.** Double-click the `.app`, or run `ue58` from your terminal. The editor's project browser should appear within ~15 seconds. Without the fix, the editor would have crashed at ~3 seconds with `SIGABRT` and dropped a `.ips` report in `~/Library/Logs/DiagnosticReports/`.

4. **Confirm the interposer actually hooked the syscalls.**
   ```sh
   DYLD_PRINT_INTERPOSING=1 ue58 2>&1 | grep -i "host_statistics64\|task_info" | head
   ```
   You should see dyld report the function replacements at load time.

5. **Open a project.** Pass a `.uproject` path through the wrapper just like you would to `UnrealEditor`:
   ```sh
   ue58 ~/Documents/Unreal\ Projects/MyProject/MyProject.uproject
   ```

6. **Uninstall when Epic ships the hotfix.**
   ```sh
   make uninstall
   ```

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
