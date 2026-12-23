# bpi-rpd-desktop

**English** | [Türkçe](README.tr.md)

Turns a minimal Armbian install on the **Banana Pi M4 Berry** into a **Raspberry Pi OS desktop** with a single script: the original RPi panel, theme and settings tools, with GPU acceleration, WiFi, Chromium, mpv and Pi-Apps.

| | |
|---|---|
| Board | Banana Pi M4 Berry (Allwinner H618, Mali-G31, RTL8821CU WiFi) |
| Image | [Armbian Trixie current minimal](https://dl.armbian.com/bananapim4berry/Trixie_current_minimal) |
| Base system | Debian 13 "trixie", arm64 |
| Session | `rpd-labwc` (Wayland, default) or `rpd-x` (X11) |

This is a community script. It is not affiliated with Raspberry Pi, Banana Pi or Armbian.

## Before you run it

The script is built for a personal desktop board and makes these choices on purpose:

- **Passwordless sudo** for your user. Any program running as that user can become root.
- **Automatic login** to the desktop. Anyone with physical access gets your session.
- **A third-party apt repository** (`archive.raspberrypi.com`) is added.
- **Pi-Apps** is installed with its official installer, fetched from the `master` branch (not pinned to a version or checksum).
- **Networking moves to NetworkManager**, so the board's IP address may change after the reboot.

There is no uninstall script. The [changed files](#changed-files) table lists what to revert; reflashing the image is the clean way back.

## Installation

1. Write the Armbian image to a microSD card, boot the board and complete Armbian's first-boot setup, including creating a normal user.
2. Connect **Ethernet**. WiFi does not work on the stock image until the script has run.
3. Run:

```bash
sudo apt update && sudo apt install -y git curl
git clone <repo-url> bpi-rpd-desktop
cd bpi-rpd-desktop
sudo bash scripts/setup.sh --dry-run   # optional: simulate the package install
sudo bash scripts/setup.sh
sudo reboot
```

4. After the reboot, log in as the same user (locally or over SSH) and check:

```bash
bash scripts/setup.sh --verify
```

The script is safe to run again. Its log is `/var/log/bpi-rpd-setup.log`.

`--dry-run` is not completely read-only: it corrects the Debian security URL, installs the RPi keyring, adds the repository and pin files and runs `apt update`. It installs none of the desktop packages.

### Settings

| Variable | Default | Meaning |
|---|---|---|
| `TARGET_USER` | the user who ran `sudo` | Who gets the desktop, autologin and sudo rule |
| `WIFI_COUNTRY` | `TR` | Wireless regulatory domain. **Set your own country code** |
| `SESSION` | `rpd-labwc` | `rpd-labwc` (Wayland) or `rpd-x` (X11) |

```bash
sudo WIFI_COUNTRY=DE SESSION=rpd-x bash scripts/setup.sh
```

## What gets installed

All packages are installed with **Recommends disabled**. With it enabled, apt pulls in 400+ extra packages, a first-run wizard and Pi-specific EEPROM tools. Anything useful that would have arrived that way is listed explicitly.

| Group | Packages |
|---|---|
| Desktop | `rpd-wayland-core` `rpd-wayland-extras` `rpd-x-core` `rpd-theme` `rpd-preferences` `pi-greeter` |
| Look | `pixtrix-theme` `pixtrix-icons` `rpd-wallpaper-trixie` `fonts-nunito-sans` |
| Accessories | `mousepad` `eom` `evince` `xarchiver` `galculator` `lxtask` |
| Settings tools | `rpcc` `pipanel` `rc-gui` `raindrop` `rasputin` `rp-prefapps` `grim` `gui-screenshot` |
| Audio, fonts, desktop integration | `pipewire-alsa` `fonts-liberation2` `xdg-utils` `xdg-user-dirs` `upower` |
| GPU (Mesa, from Debian) | `libgl1-mesa-dri` `libegl-mesa0` `libgles2` `libgbm1` `mesa-vulkan-drivers` `mesa-utils` |
| Applications | `chromium` `chromium-sandbox` `chromium-l10n` `rpi-chromium-mods` `mpv` |
| Network | `network-manager` `iw` `wireless-regdb` `rfkill` |
| Outside apt | [Pi-Apps](https://github.com/Botspot/pi-apps) |

## Problems and fixes

Raspberry Pi's desktop packages assume Raspberry Pi hardware, and Armbian makes a few choices that get in the way. This is what breaks and how the script handles it.

### 1. The RPi repository must not replace the system

**Problem:** `archive.raspberrypi.com` also ships Mesa, kernel, firmware, ffmpeg, systemd and pipewire builds. RPi's Mesa targets VideoCore, and an RPi kernel or firmware does not belong on an Allwinner board.

**Fix:** `/etc/apt/preferences.d/raspi-pin` gives the repository priority 500, and `-1` (never install) to the source packages `mesa`, `linux*`, `raspberrypi-firmware`, `firmware-nonfree`, `raspi-firmware`, `rpi-eeprom`, `ffmpeg`, `libcamera`, `pipewire` and `systemd`. `libdrm` is deliberately **not** blocked, because RPi's wlroots needs the newer `libdrm2`.

The repository's keyring package is downloaded and checked against a SHA-256 hard-coded in the script before it is installed.

### 2. WiFi does not work

**Problem:** the WiFi chip is a USB RTL8821CU (`0bda:c820`). Armbian's board support package blacklists its kernel driver `rtw88_8821cu` in `/etc/modprobe.d/8821cu.conf`. On top of that, `raspberrypi-sys-mods` (pulled in by the desktop) sets `rfkill default_state=0`, which leaves radios off.

**Fix:** the blacklist line is commented out. `/etc/modprobe.d/zz-bpi-wifi.conf` sets `rfkill default_state=1` and the regulatory domain. The `zz-` prefix makes it load last so it wins.

**Note:** an `armbian-bsp` update can restore the blacklist. Run the script again if WiFi disappears.

### 3. The desktop renders on the CPU (Wayland)

**Problem:** `labwc-pi` picks the software renderer (`WLR_RENDERER=pixman`) on anything that is not a Pi 4 or Pi 5.

**Fix:** `/etc/xdg/labwc/environment` and `/etc/xdg/labwc-greeter/environment` get `WLR_RENDERER=gles2` and `WLR_DRM_FORCE_LIBLIFTOFF=0`. The `panfrost` module is loaded at boot and the user joins the `video`, `render` and `input` groups.

### 4. No GPU acceleration on X11

**Problem:** `glamor-test.service` disables glamor for the same "not a Pi" reason. The board also has two DRM devices: display output (`sun4i-drm`, `card0`) and GPU (`panfrost`, `card1` / `renderD128`), so Xorg needs to be told how to set them up.

**Fix:** `glamor-test.service` and `rp1-test.service` are masked, `20-noglamor.conf` is removed, and `/etc/X11/xorg.conf.d/20-sun4i-panfrost.conf` marks `sun4i-drm` as the primary GPU with the `modesetting` driver.

### 5. Chromium and mpv defaults are conservative

**Fix:** `/etc/chromium.d/99-panfrost` adds `--ignore-gpu-blocklist --enable-gpu-rasterization --ozone-platform-hint=auto`. `/etc/mpv/mpv.conf` gets `vo=gpu` and `profile=fast`.

### 6. Control Centre is wider than the screen

**Problem:** the "About" plugin prints the very long image build command from the apt history on one line, stretching the window to about 2500 px.

**Fix:** the plugin `librpcc_about.so` is moved aside with `dpkg-divert`, so package updates do not bring it back. To restore it:

```bash
sudo dpkg-divert --rename --remove /usr/lib/aarch64-linux-gnu/rpcc/librpcc_about.so
```

### 7. Pi-Apps reports "MISSING Default Debian Repositories"

**Problem:** Armbian writes the Debian security repository as `http://security.debian.org/`. Pi-Apps expects the standard form.

**Fix:** the URL in `/etc/apt/sources.list.d/debian.sources` becomes `http://security.debian.org/debian-security`.

### 8. The panel WiFi menu needs NetworkManager

**Fix:** `/etc/netplan/99-network-manager.yaml` sets the netplan renderer to `NetworkManager`. `systemd-networkd-wait-online.service` is disabled. This takes effect after the reboot.

### 9. Login, sudo and boot

- `/etc/sudoers.d/90-<user>-nopasswd`, validated with `visudo` before it is installed.
- `/etc/lightdm/lightdm.conf` gets autologin, the session and the matching greeter; the default target becomes `graphical.target`.
- The initramfs is updated at the end.

## Known limitations

- **No hardware video decoding.** Debian's ffmpeg and Chromium do not support the H618 decoder (cedrus). Video is decoded on the CPU; the GPU only displays it.
- **No Vulkan acceleration to rely on.** PanVK does not officially support this GPU and the script does not enable it.
- Only Debian trixie on arm64 is accepted; the script stops on anything else. It is written for this board's WiFi chip and display hardware.
- The keyring package URL contains a version number. If Raspberry Pi removes that version, the download fails and `KEY_DEB` / `KEY_SHA256` in the script need updating.

## Troubleshooting

| Symptom | What to check |
|---|---|
| Black screen or login loop | Over SSH, switch to X11: `sudo SESSION=rpd-x bash scripts/setup.sh`, then reboot. Logs: `journalctl -b -u lightdm`, `~/.xsession-errors` |
| Slow drawing | `eglinfo -B -p gbm`, `es2_info` or `glxinfo -B` should report `Mali-G31 (Panfrost)` |
| `llvmpipe` listed in `eglinfo` | Normal: it is the software "Device platform" entry. Judge by the GBM platform |
| No WiFi | `lsmod \| grep rtw88`, `rfkill list`, `sudo dmesg \| grep rtw`, `nmtui` |

## Changed files

| Path | Change |
|---|---|
| `/etc/apt/sources.list.d/raspi.sources` | RPi repository |
| `/etc/apt/preferences.d/raspi-pin` | Pin rules |
| `/etc/apt/sources.list.d/debian.sources` | Security URL |
| `/etc/modprobe.d/8821cu.conf` | Blacklist commented out |
| `/etc/modprobe.d/zz-bpi-wifi.conf` | rfkill and regulatory domain |
| `/etc/modules-load.d/panfrost.conf` | Load Panfrost at boot |
| `/etc/xdg/labwc*/environment` | GLES2 renderer |
| `/etc/X11/xorg.conf.d/20-sun4i-panfrost.conf` | Xorg GPU setup |
| `/etc/chromium.d/99-panfrost` | Chromium flags |
| `/etc/mpv/mpv.conf` | Video output |
| `/etc/netplan/99-network-manager.yaml` | Renderer |
| `/etc/sudoers.d/90-<user>-nopasswd` | Passwordless sudo |
| `/etc/lightdm/lightdm.conf`, `/etc/X11/default-display-manager` | Autologin |

## Repository layout

```
scripts/setup.sh   the installer
SKILL.md           notes in Claude Code skill format (Turkish)
README.md          this file
README.tr.md       Turkish version
LICENSE            MIT license
```

The script's comments and console messages are in Turkish (`HATA` = error, `UYARI` = warning).

## References

- [raspberrypi-ui](https://github.com/raspberrypi-ui): source of the RPi desktop components
- [rpios-look](https://github.com/b1ack0p/rpios-look): similar project for amd64 that repackages the packages; on arm64 the RPi repository can be used directly

## License

[MIT](LICENSE). It covers this script and documentation only; the software the script installs keeps its own licenses.
