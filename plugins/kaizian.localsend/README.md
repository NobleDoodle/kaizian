# LocalSend

![LocalSend panel with an incoming request, next to its Settings view](preview.png)

[LocalSend](https://localsend.org/) in the Kaizian bar, running in the background: discover nearby devices, send files, a folder or clipboard text, answer incoming requests and follow transfers, without the LocalSend app.

It comes with Kaizian, in the `kaizian-plugins` package, with its controller in `kaizian-localsend-controller`, and is updated with Kaizian (`kaizian update`). The shipped bar layouts place its icon on the right. Settings > Plugins, or `kaizian plugin disable kaizian.localsend`, turns it off (`kaizian plugin remove` also only turns a packaged plugin off). The LocalSend app is not needed; quit it if it runs, since both receive on port `53317`.

## Features

- A bar icon from the bar's icon font, 󱜠, and 󱜡 while the receiver is off; the urgent color and a slow pulse mark a waiting request, and the tooltip shows the receiver's state and how many devices are nearby.
- **A receiver switch:** the panel's first row, a right-click on the icon, or `o`. Off stops the controller: nothing listens on port `53317` and nothing is announced. A pending request is declined and a transfer under way is cancelled. Kept across shell restarts in `$XDG_STATE_HOME/kaizian/localsend-receiver`.
- **The panel opens for a request,** on its main view, except while the screen is locked. Accept and Decline (`a` / `n`) wait one second after it opens, so a letter typed for another window cannot answer for you. Turn it off in Settings.
- **Hidden while you are away:** *Hide after inactivity* (off, or 5 to 60 minutes without keyboard or mouse input; a playing video counts as present) and *Hide while locked* (on) stop the receiver and bring it back when you return. A transfer under way finishes first.
- **Settings:** the device name nearby devices see, the folder received files go to, opening the panel for a request, and notifications, in `$XDG_STATE_HOME/kaizian/localsend-settings.json`. A new name or folder restarts the receiver, so it waits while a request or transfer is in progress.
- Nearby-device discovery over LocalSend protocol v2.2, TLS certificate pinning, and a private Unix management socket.
- Received text is copied to the clipboard (`wl-copy`) and listed as **Text message · COPIED**.
- **About:** the plugin and controller versions, port, fingerprint, license, and links to the source and to the plugin this one comes from.

### Privacy

- While the receiver is on and you are present, it listens on TCP and UDP `53317` on every network and announces your device name. Nothing is accepted without your click. Turn it off on networks you do not trust.
- A request shows the name the sender chose. Any device can call itself "Alex's Phone", so accept only what you expect.

## Use

1. Open the LocalSend bar panel.
2. Choose **Files**, **Folder**, or **Clipboard**.
3. Select a nearby device.
4. Accept or decline incoming requests directly in the panel.

Keyboard shortcuts while the panel is open:

| Key | Action |
| --- | --- |
| `o` | Turn the receiver on or off |
| `f` | Choose files |
| `d` | Choose a folder |
| `c` | Select clipboard text |
| `1`–`9` | Send to the nearby device on that row |
| `a` / `n` | Accept / decline an incoming request |
| `x` or `Delete` | Cancel the active transfer, or else clear the selection |
| `r` | Search for nearby devices |
| `s` | Settings: `e` device name, `f` save folder, `t` hide after inactivity, `w` hide while locked, `o` open on request, `n` notifications, `x` reset, `s` back |
| `?` | About: `g` source, `i` report an issue, `u` upstream, `?` back |
| `Esc` | Leave the name field or view, then close the panel |
| `Tab` | Move to the neighboring bar panel |

The device name is the one set in Settings. Without one, the receiver uses the alias from an existing LocalSend installation, or else the machine hostname.

## Runtime Data

- Management socket: `$XDG_RUNTIME_DIR/kaizian-localsend.sock`
- Persistent identity: `$XDG_STATE_HOME/kaizian/localsend-controller/identity.pem`
- Controller: `/usr/lib/kaizian/localsend-controller` (the `kaizian-localsend-controller` package)
- Settings: `$XDG_STATE_HOME/kaizian/localsend-settings.json`
- Incoming files: the folder chosen in Settings, otherwise the XDG Downloads directory, normally `~/Downloads`

The socket and identity are created with mode `0600`. Incoming transfers are never accepted automatically. The identity stays when the plugin is turned off, so the device fingerprint does not change; remove `$XDG_STATE_HOME/kaizian/localsend-controller` to reset it.

## Build and check

Kaizian's `extras/build.sh` builds the controller from `controller/` into the `kaizian-localsend-controller` package, which installs it as `/usr/lib/kaizian/localsend-controller`. `bin/localsend-controller` is a short launcher that runs it; `LOCALSEND_CONTROLLER_BINARY` points the launcher at a local build instead:

```bash
cargo fmt --manifest-path controller/Cargo.toml -- --check
cargo clippy --manifest-path controller/Cargo.toml --all-targets --locked -- -D warnings
cargo test --manifest-path controller/Cargo.toml --locked
```

## Architecture

`service/Receiver.qml` supervises one foreground controller process for the shell session. The launcher at `bin/localsend-controller` replaces itself with the packaged controller. `widget/LocalSendBar.qml` is a thin per-monitor view that communicates with the service through short JSON RPC commands.

The Rust controller uses LocalSend's official core library at pinned commit `af0416be50770a97760f7070684bc667b759a15c`. It provides discovery, HTTPS transport, transfer decisions, progress, and cancellation without wrapping the interactive LocalSend CLI.

## Credits

Derived from [omarchy-localsend](https://github.com/cryptobredda/omarchy-localsend) by cryptobredda (MIT).

## License

[MIT](LICENSE). LocalSend and the Rust dependencies keep their own licenses.
