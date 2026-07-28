# Global Maximise Window Shortcut setup

Work from top to bottom. Tags:

- **`[YOU]`** — pause; the user must complete this step.
- **`[AGENT]`** — the agent runs the command or check.
- **`[SCRIPT]`** — run the repository script.

## 0. Preconditions

### 0.1 `[AGENT]` Confirm macOS and the British keyboard layout

```bash
test "$(uname -s)" = Darwin
sw_vers
uname -m
defaults read com.apple.HIToolbox AppleSelectedInputSources
```

The shortcut targets the dedicated `§` key on a British/ISO keyboard. Apple
Silicon and Intel Macs are supported.

### 0.2 `[AGENT]` Check Command Line Tools

```bash
xcrun --find clang
xcrun --sdk macosx --show-sdk-path
```

If either command fails, continue to 0.3. Otherwise go to section 1.

### 0.3 `[YOU]` Install Command Line Tools

```bash
xcode-select --install
```

Finish Apple's installer, then ask the agent to repeat 0.2.

## 1. Install

### 1.1 `[SCRIPT]` Run the installer

```bash
chmod +x install.sh verify.sh uninstall.sh tests/test.sh
./install.sh
```

The script compiles and signs the native app, installs it under
`~/Applications`, and starts its per-user login service. It does not use sudo,
Homebrew, or a third-party window manager.

## 2. Accessibility

### 2.1 `[YOU]` Approve the helper if requested

Open **System Settings → Privacy & Security → Accessibility** and enable
**Global Maximise Window Shortcut**.

This permission lets the helper resize the focused window. Do not grant Input
Monitoring or Full Disk Access.

### 2.2 `[AGENT]` Verify

```bash
./verify.sh
```

Every check should report `PASS`. If Accessibility was just enabled and the
service does not respond, toggle its Accessibility entry off and on once. Do
not rebuild or reinstall between approval and the functional test.

## 3. Functional test

### 3.1 `[YOU]` Test the shortcut

For Terminal, Chrome, Finder, and one Electron app:

1. Focus a normal, non-full-screen window.
2. Press **Command + §**.
3. Confirm the window fills the usable display while the menu bar and Dock
   remain visible.
4. Press **Command + §** again.
5. Confirm the previous size and position are restored.

Move a window mostly onto an external display and repeat the test. It should
maximise on that display.

## 4. Completion criteria

- [ ] `./verify.sh` reports PASS for every check.
- [ ] The menu bar and Dock remain visible after maximising.
- [ ] A second press restores the previous frame.
- [ ] Terminal, Chrome, Finder, and an Electron app work.
- [ ] An external-display window maximises on the correct display.
- [ ] The LaunchAgent returns after logging out and back in.

## Troubleshooting

| Problem | Action |
|---|---|
| Compiler or SDK missing | Complete step 0.3 |
| Shortcut does nothing | Enable Accessibility, then rerun `./verify.sh` |
| Shortcut registration fails | Remove any other app using Command + §, then rerun `./install.sh` |
| Window will not reach every edge | The app may impose size constraints |
| Second press does not restore | The helper restarted and forgot its in-memory restore frame |
| Service is not running | Inspect `~/Library/Logs/GlobalMaximiseWindowShortcut.log` |
