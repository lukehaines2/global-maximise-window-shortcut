# global-maximise-window-shortcut

A tiny native macOS helper that binds **Command + §** globally.

Press the shortcut once to expand the focused window to the maximum usable area
of its current display. Press it again to restore the window's previous size and
position. It does not enter immersive full screen, so the menu bar and Dock stay
available.

## Behaviour

- Uses the physical `§` key on British/ISO keyboards.
- Works across applications and external displays.
- Chooses the display containing most of the focused window.
- Keeps restore frames in memory for the current helper session.
- Silently ignores full-screen, minimised, fixed-size, and missing windows.
- Runs invisibly at login with no Dock or menu-bar icon.
- Requires Accessibility permission, but not Input Monitoring or Full Disk
  Access.

The helper uses `NSScreen.visibleFrame`, which excludes the menu bar and Dock,
rather than macOS immersive full-screen mode.

## Install on another Mac

```bash
git clone git@github.com:lukehaines2/global-maximise-window-shortcut.git
cd global-maximise-window-shortcut
```

Open the folder in Codex or another coding agent and paste
`AGENT_PROMPT.txt`, or install directly:

```bash
./install.sh
./verify.sh
```

The installer is idempotent and requires only Apple's Command Line Tools. It
builds for the current Mac, preserves an identical installed app so its
Accessibility approval remains valid, and starts it at login through macOS
Launch Services. No Homebrew dependency or third-party window manager is
required.

## Files installed

| Path | Purpose |
|---|---|
| `~/Applications/Global Maximise Window Shortcut.app` | Native helper |
| `~/Library/LaunchAgents/com.lukehaines.global-maximise-window-shortcut.plist` | Starts at login |
| `~/Library/Logs/GlobalMaximiseWindowShortcut.log` | Runtime log |

## Uninstall

```bash
./uninstall.sh
```

## Development checks

```bash
./tests/test.sh
```

This performs strict compilation, ad-hoc signing, plist validation, shell
syntax checks, and multi-display geometry tests without installing the helper.

## Limitations

- The restore frame is forgotten when the helper restarts or you log out.
- macOS may constrain windows whose applications impose their own minimum or
  maximum size.
- `§` is a dedicated key on British/ISO keyboards. Other keyboard layouts may
  not expose the same physical key.
