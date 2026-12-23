# bpi-rpi-desktop

**English** | [Türkçe](README.tr.md)

![Raspberry Pi OS desktop running on the Banana Pi M4 Berry](img/desktop.jpg)

*The screenshot shows the `edge` kernel, upgraded by hand with `armbian-config` after installation. The image below ships `current`.*

Turns a minimal Armbian install on the **Banana Pi M4 Berry** into a **Raspberry Pi OS desktop** with a single script: the original RPi panel, theme and settings tools, with GPU acceleration, WiFi, Chromium, mpv and Pi-Apps.

|             |                                                                                                 |
| ----------- | ----------------------------------------------------------------------------------------------- |
| Board       | Banana Pi M4 Berry (Allwinner H618, Mali-G31, RTL8821CU WiFi)                                   |
| Image       | [Armbian Trixie current minimal](https://dl.armbian.com/bananapim4berry/Trixie_current_minimal) |
| Base system | Debian 13 "trixie", arm64                                                                       |
| Session     | `rpd-labwc` (Wayland, default) or `rpd-x` (X11)                                                 |

This is a community script. It is not affiliated with Raspberry Pi, Banana Pi or Armbian.

## Before you run it

The script asks before it does the following. The defaults are **yes**, chosen for a personal desktop board:

- **Passwordless sudo** (optional). Any program running as your user can become root.
- **Automatic login** (optional). Anyone with physical access gets your session.
- **Pi-Apps** (optional), installed with its official installer from the `master` branch (not pinned to a version or checksum).

These always happen:

- A **third-party apt repository** from Raspberry Pi is added (see [third-party sources](#third-party-sources)).
- **Networking moves to NetworkManager**, so the board's IP address may change after the reboot.

There is no uninstall script. The [changed files](#changed-files) table lists what to revert; reflashing the image is the clean way back.

## Installation

1. Write the Armbian image to a microSD card, boot the board and complete Armbian's first-boot setup, including creating a normal user.
2. Connect **Ethernet**. WiFi does not work on the stock image until the script has run.
3. Run:

```bash
sudo apt update && sudo apt install -y git curl
git clone https://github.com/semihnoir/bpi-rpi-desktop
cd bpi-rpi-desktop
sudo bash scripts/setup.sh --dry-run   # optional: simulate the package install
sudo bash scripts/setup.sh             # asks a few questions, then installs
sudo reboot
```

4. After the reboot, log in as the same user (locally or over SSH) and check:

```bash
bash scripts/setup.sh --verify
```

The script is safe to run again. Its log is `/var/log/bpi-rpi-setup.log`.

`--dry-run` is not completely read-only: it corrects the Debian security URL, installs the RPi keyring, adds the repository and pin files and runs `apt update`. It installs none of the desktop packages.

### Questions and settings

The first question is the script's own language (English or Turkish). Press Enter to accept the value in brackets. A summary is shown and confirmed before anything changes.

| Question          | Variable                       | Default                                                   |
| ----------------- | ------------------------------ | --------------------------------------------------------- |
| Script language   | `SCRIPT_LANG` (`en` / `tr`)    | `tr` if the system is Turkish, otherwise `en`             |
| System language   | `LOCALE`                       | Turkish: `tr_TR.UTF-8`; English: current system value     |
| Time zone         | `TIMEZONE`                     | Turkish: `Europe/Istanbul`; English: current system value |
| Keyboard layout   | `KEYBOARD`                     | Turkish: `tr`; English: current system value              |
| WiFi country code | `WIFI_COUNTRY`                 | From the time zone, otherwise `TR`                        |
| Session           | `SESSION`                      | `rpd-labwc` (Wayland); `rpd-x` is X11                     |
| Automatic login   | `AUTOLOGIN` (`yes` / `no`)     | `yes`                                                     |
| Passwordless sudo | `NOPASSWD_SUDO` (`yes` / `no`) | `yes`                                                     |
| Pi-Apps           | `PI_APPS` (`yes` / `no`)       | `yes`                                                     |
| (not asked)       | `TARGET_USER`                  | The user who ran `sudo`                                   |

A variable set on the command line skips its question. `--yes` asks nothing and keeps the current system language, time zone and keyboard unless you set them:

```bash
sudo SCRIPT_LANG=en LOCALE=de_DE.UTF-8 TIMEZONE=Europe/Berlin KEYBOARD=de PI_APPS=no bash scripts/setup.sh --yes
```

Choices are saved to `/etc/bpi-rpi-setup.conf`. On the next run they are the defaults, and `--verify` checks against them. Answering `no` later removes the autologin or the sudo rule that the script added. An already installed Pi-Apps is not removed.

## What gets installed

All packages are installed with **Recommends disabled**. With it enabled, apt pulls in 400+ extra packages, a first-run wizard and Pi-specific EEPROM tools. Anything useful that would have arrived that way is listed explicitly.

| Group                             | Packages                                                                                        |
| --------------------------------- | ----------------------------------------------------------------------------------------------- |
| Desktop                           | `rpd-wayland-core` `rpd-wayland-extras` `rpd-x-core` `rpd-theme` `rpd-preferences` `pi-greeter` |
| Look                              | `pixtrix-theme` `pixtrix-icons` `rpd-wallpaper-trixie` `fonts-nunito-sans`                      |
| Accessories                       | `mousepad` `eom` `evince` `xarchiver` `galculator` `lxtask`                                     |
| Settings tools                    | `rpcc` `pipanel` `rc-gui` `raindrop` `rasputin` `rp-prefapps` `grim` `gui-screenshot`           |
| Audio, fonts, desktop integration | `pipewire-alsa` `fonts-liberation2` `xdg-utils` `xdg-user-dirs` `upower`                        |
| GPU (Mesa, from Debian)           | `libgl1-mesa-dri` `libegl-mesa0` `libgles2` `libgbm1` `mesa-vulkan-drivers` `mesa-utils`        |
| Applications                      | `chromium` `chromium-sandbox` `chromium-l10n` `rpi-chromium-mods` `mpv`                         |
| Language and keyboard             | `locales` `tzdata` `keyboard-configuration`                                                     |
| Network                           | `network-manager` `iw` `wireless-regdb` `rfkill`                                                |
| Outside apt, optional             | Pi-Apps: <https://github.com/Botspot/pi-apps>                                                   |

## Third-party sources

| Source                      | Address                                                                                                                         | Used for                               |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------- |
| Raspberry Pi apt repository | <http://archive.raspberrypi.com/debian>                                                                                         | Desktop, theme, settings tools         |
| Its keyring package         | <http://archive.raspberrypi.com/debian/pool/main/r/raspberrypi-archive-keyring/raspberrypi-archive-keyring_2025.1+rpt1_all.deb> | Repository signature (SHA-256 checked) |
| Pi-Apps repository          | <https://github.com/Botspot/pi-apps>                                                                                            | App store (optional)                   |
| Pi-Apps installer           | <https://raw.githubusercontent.com/Botspot/pi-apps/master/install>                                                              | What the script runs to install it     |
| Armbian image               | <https://dl.armbian.com/bananapim4berry/Trixie_current_minimal>                                                                 | Base system                            |

## Problems and fixes

Raspberry Pi's desktop packages assume Raspberry Pi hardware, and Armbian makes a few choices that get in the way. This is what breaks and how the script handles it.

### 1. The RPi repository must not replace the system

**Problem:** `archive.raspberrypi.com` also ships Mesa, kernel, firmware, ffmpeg, systemd and pipewire builds. RPi's Mesa targets VideoCore, and an RPi kernel or firmware does not belong on an Allwinner board.

**Fix:** `/etc/apt/preferences.d/raspi-pin` gives the repository priority 500, and `-1` (never install) to the source packages `mesa`, `linux*`, `raspberrypi-firmware`, `firmware-nonfree`, `raspi-firmware`, `rpi-eeprom`, `ffmpeg`, `libcamera`, `pipewire` and `systemd`. `libdrm` is deliberately **not** blocked, because RPi's wlroots needs the newer `libdrm2`.

The repository's keyring package is downloaded and checked against a SHA-256 hard-coded in the script before it is installed.

### 2. WiFi does not work

**Problem:** the WiFi chip is a USB RTL8821CU (`0bda:c820`). Armbian's board support package blacklists its kernel driver `rtw88_8821cu` in `/etc/modprobe.d/8821cu.conf`. On top of that, `raspberrypi-sys-mods` (pulled in by the desktop) sets `rfkill default_state=0`, which leaves radios off.

**Fix:** the blacklist line is commented out. `/etc/modprobe.d/zz-bpi-wifi.conf` sets `rfkill default_state=1` and the regulatory domain. The `zz-` prefix makes it load last so it wins.

**After a kernel upgrade:** changing the kernel (for example through `armbian-config`), or an `armbian-bsp` update, puts the driver back on the blacklist. Run the script again and it removes it:

```bash
sudo bash scripts/setup.sh --yes
sudo reboot
```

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

### 9. Language, login, sudo and boot

- The chosen locale is generated, the time zone set and the keyboard written to `/etc/default/keyboard`. labwc does not read that file, so `XKB_DEFAULT_LAYOUT` is also added to its `environment` files.
- If you chose passwordless sudo: `/etc/sudoers.d/90-<user>-nopasswd`, validated with `visudo` before it is installed.
- `/etc/lightdm/lightdm.conf` gets the session, the matching greeter and, if chosen, autologin; the default target becomes `graphical.target`.
- The initramfs is updated at the end.

## Known limitations

- **No hardware video decoding.** Debian's ffmpeg and Chromium do not support the H618 decoder (cedrus). Video is decoded on the CPU; the GPU only displays it.
- **No Vulkan acceleration to rely on.** PanVK does not officially support this GPU and the script does not enable it.
- Only Debian trixie on arm64 is accepted; the script stops on anything else. It is written for this board's WiFi chip and display hardware.
- The keyring package URL contains a version number. If Raspberry Pi removes that version, the download fails and `KEY_DEB` / `KEY_SHA256` in the script need updating.

## Troubleshooting

| Symptom                        | What to check                                                                                                                                  |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| Black screen or login loop     | Over SSH, switch to X11: `sudo SESSION=rpd-x bash scripts/setup.sh --yes`, then reboot. Logs: `journalctl -b -u lightdm`, `~/.xsession-errors` |
| Slow drawing                   | `eglinfo -B -p gbm`, `es2_info` or `glxinfo -B` should report `Mali-G31 (Panfrost)`                                                            |
| `llvmpipe` listed in `eglinfo` | Normal: it is the software "Device platform" entry. Judge by the GBM platform                                                                  |
| No WiFi                        | `lsmod \| grep rtw88`, `rfkill list`, `sudo dmesg \| grep rtw`, `nmtui`                                                                        |

## Changed files

| Path                                                            | Change                       |
| --------------------------------------------------------------- | ---------------------------- |
| `/etc/apt/sources.list.d/raspi.sources`                         | RPi repository               |
| `/etc/apt/preferences.d/raspi-pin`                              | Pin rules                    |
| `/etc/apt/sources.list.d/debian.sources`                        | Security URL                 |
| `/etc/modprobe.d/8821cu.conf`                                   | Blacklist commented out      |
| `/etc/modprobe.d/zz-bpi-wifi.conf`                              | rfkill and regulatory domain |
| `/etc/modules-load.d/panfrost.conf`                             | Load Panfrost at boot        |
| `/etc/xdg/labwc*/environment`                                   | GLES2 renderer               |
| `/etc/X11/xorg.conf.d/20-sun4i-panfrost.conf`                   | Xorg GPU setup               |
| `/etc/chromium.d/99-panfrost`                                   | Chromium flags               |
| `/etc/mpv/mpv.conf`                                             | Video output                 |
| `/etc/netplan/99-network-manager.yaml`                          | Renderer                     |
| `/etc/sudoers.d/90-<user>-nopasswd`                             | Passwordless sudo            |
| `/etc/lightdm/lightdm.conf`, `/etc/X11/default-display-manager` | Session, greeter, autologin  |
| `/etc/locale.gen`, `/etc/default/locale`                        | System language              |
| `/etc/localtime`, `/etc/timezone`                               | Time zone                    |
| `/etc/default/keyboard`                                         | Keyboard layout              |
| `/etc/bpi-rpi-setup.conf`                                       | Saved choices                |

## Repository layout

```
scripts/setup.sh   the installer
SKILL.md           notes in Claude Code skill format (Turkish)
README.md          this file
README.tr.md       Turkish version
LICENSE            MIT license
```

Turkish console messages are written without Turkish-specific letters so they stay readable on a plain console.

## References

- [raspberrypi-ui](https://github.com/raspberrypi-ui): source of the RPi desktop components
- [rpios-look](https://github.com/b1ack0p/rpios-look): similar project for amd64 that repackages the packages; on arm64 the RPi repository can be used directly

## License

[MIT](LICENSE). It covers this script and documentation only; the software the script installs keeps its own licenses.
