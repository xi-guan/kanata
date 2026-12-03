# kanata macOS setup guide

## prerequisites

- Rust toolchain (`rustup`)
- Karabiner-DriverKit-VirtualHIDDevice system extension installed and activated
  - download from https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/releases
  - run the installer pkg, then activate in System Settings → Privacy & Security
- sudo access

## 1. build and install

```bash
git clone https://github.com/jtroo/kanata.git
cd kanata
cargo build --release
sudo install -d -o root -g wheel -m 755 "/Library/Application Support/kanata"
sudo install -d -o root -g wheel -m 755 "/Library/Logs/kanata"
sudo install -o root -g wheel -m 755 target/release/kanata "/Library/Application Support/kanata/kanata"
```

the daemon runs as root, so the binary lives in a root-owned directory: anything running as your user could replace a file in `/usr/local/bin` or `~/.config`.

## 2. create self-signed certificate (one-time)

this prevents macOS from invalidating Input Monitoring permission every time the binary is replaced.

1. open **Keychain Access**
2. menu: **Keychain Access → Certificate Assistant → Create a Certificate**
3. name: `kanata-signing`, Identity Type: **Self Signed Root**, Certificate Type: **Code Signing**
4. click Create

sign the binary:

```bash
sudo codesign --force --sign "kanata-signing" "/Library/Application Support/kanata/kanata"
```

## 3. grant Input Monitoring permission

System Settings → Privacy & Security → Input Monitoring → add `/Library/Application Support/kanata/kanata` (press ⌘⇧G in the file picker to type the path) → enable

this only needs to be done once as long as you re-sign with the same certificate after each rebuild.

## 4. find your device name

```bash
sudo "/Library/Application Support/kanata/kanata" --list
```

note the product_key of the keyboard you want to remap.

## 5. config files

all config files go in `~/.config/kanata/`.

### kanata.kbd

```
(defcfg
  process-unmapped-keys yes
  macos-dev-names-include "Gaming Keyboard"  ;; replace with your device name
)

(defsrc)

(deflayermap (base)
  rctl ralt
  lmet lalt
  lalt lmet
)
```

### com.kanata.daemon.plist

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.kanata.daemon</string>
    <key>ProgramArguments</key>
    <array>
        <string>/Library/Application Support/kanata/kanata</string>
        <string>--nodelay</string>
        <string>-c</string>
        <string>/Users/YOUR_USERNAME/.config/kanata/kanata.kbd</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ThrottleInterval</key>
    <integer>10</integer>
    <key>StandardOutPath</key>
    <string>/Library/Logs/kanata/kanata.out.log</string>
    <key>StandardErrorPath</key>
    <string>/Library/Logs/kanata/kanata.err.log</string>
</dict>
</plist>
```

replace `YOUR_USERNAME` with your actual username.

### org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon.plist

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple Computer//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
  <dict>
    <key>Label</key>
    <string>org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon</string>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>ProgramArguments</key>
    <array>
      <string>/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon</string>
    </array>
  </dict>
</plist>
```

## 6. install services

```bash
# karabiner vhid daemon
sudo cp ~/.config/kanata/org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon.plist /Library/LaunchDaemons/
sudo launchctl load /Library/LaunchDaemons/org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon.plist

# kanata daemon
sudo cp ~/.config/kanata/com.kanata.daemon.plist /Library/LaunchDaemons/
sudo launchctl load /Library/LaunchDaemons/com.kanata.daemon.plist
```

## 7. verify

```bash
# check services are running
sudo launchctl list | grep -E "kanata|Karabiner"

# check logs
cat /Library/Logs/kanata/kanata.out.log
cat /Library/Logs/kanata/kanata.err.log
```

## daily operations

### rebuild and deploy

run from the kanata repo root:

```bash
./bin/release.sh
```

this runs: build → review plist changes → stop service → copy binary → codesign → install plists → start service.

the plists in `~/.config/kanata/` are writable by anything running as your user, so before installing one as root the script compares it with the installed copy, prints the diff and asks `[y/N]`. answering N installs nothing and leaves the running service alone.

### restart service

```bash
sudo launchctl bootout system /Library/LaunchDaemons/com.kanata.daemon.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/com.kanata.daemon.plist
```

### uninstall

run from the kanata repo root:

```bash
./bin/uninstall.sh
```

## troubleshooting

### mapping not working

1. check stderr: `cat /Library/Logs/kanata/kanata.err.log`
   - `IOHIDDeviceOpen error: not permitted` → Input Monitoring permission issue, re-add the binary
   - `failed to seize any registered device` → device name mismatch or another app has exclusive access
2. check stdout: `cat /Library/Logs/kanata/kanata.out.log`
   - confirm `keyboard grabbed, entering event processing loop` appears
3. run with debug logging: `sudo RUST_LOG=debug "/Library/Application Support/kanata/kanata" --nodelay -c ~/.config/kanata/kanata.kbd`

### after replacing binary, permission revoked

if you forgot to codesign, or used a different certificate:
1. System Settings → Input Monitoring → remove kanata → re-add
2. `sudo codesign --force --sign "kanata-signing" "/Library/Application Support/kanata/kanata"`
3. restart service
