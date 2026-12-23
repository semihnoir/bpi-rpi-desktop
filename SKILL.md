---
name: bpi-rpi-desktop
description: Banana Pi M4 Berry (Allwinner H618) uzerindeki Armbian Debian 13 trixie'ye Raspberry Pi OS masaustunu kurar - WiFi blacklist, Panfrost GPU, chromium, mpv, pi-apps, sifresiz sudo, otomatik giris. Bu kurulumu tekrarlamak, onarmak veya sorun gidermek istendiginde kullan.
---

# Banana Pi M4 Berry -> Raspberry Pi masaustu

## Calistirma
```bash
sudo bash ~/.claude/skills/bpi-rpi-desktop/scripts/setup.sh --dry-run
sudo bash ~/.claude/skills/bpi-rpi-desktop/scripts/setup.sh
sudo reboot
bash ~/.claude/skills/bpi-rpi-desktop/scripts/setup.sh --verify
```
Gunluk: `/var/log/bpi-rpi-setup.log`. Betik tekrar calistirilabilir.
Betik etkilesimlidir (`--yes` ile sormaz). Degiskenler: `SCRIPT_LANG` (en|tr), `LOCALE`, `TIMEZONE`, `KEYBOARD`,
`WIFI_COUNTRY`, `SESSION` (`rpd-labwc` | `rpd-x`), `AUTOLOGIN`, `NOPASSWD_SUDO`, `PI_APPS` (yes|no), `TARGET_USER`.
Secimler `/etc/bpi-rpi-setup.conf` dosyasina kaydedilir.
Yeni bir karta tasirken bu klasoru (`~/.claude/skills/bpi-rpi-desktop`) kopyalamak yeterli.

## Adimlar ve nedenleri
1. **RPi deposu** (`archive.raspberrypi.com/debian trixie main`), anahtar paketi sha256 ile dogrulanir.
   Mesa, cekirdek, firmware, ffmpeg, systemd, pipewire RPi'den engellenir (`/etc/apt/preferences.d/raspi-pin`):
   RPi Mesa'si VideoCore icindir. libdrm engellenmez; RPi wlroots yeni libdrm2 ister.
2. **Recommends kapali** kurulur (Armbian varsayilani); gerekenler `PACKAGES` icinde.
3. **WiFi**: cip USB RTL8821CU (`0bda:c820`). `armbian-bsp` `/etc/modprobe.d/8821cu.conf` icinde cekirdek
   surucusu `rtw88_8821cu`'yu blacklist'ler; satir yorumlanir. BSP guncellemesi geri getirebilir.
   `raspberrypi-sys-mods` `rfkill default_state=0` yazar -> `zz-bpi-wifi.conf` ile ezilir.
4. **GPU**: Mali-G31 / panfrost (`card1`, `renderD128`); ekran `sun4i-drm` (`card0`).
   - `labwc-pi` Pi 4/5 disinda `WLR_RENDERER=pixman` (yazilim) secer -> `/etc/xdg/labwc*/environment` ile `gles2`.
   - `gldriver-test`'in `glamor-test.service`'i X11'de glamor'u kapatir -> maskelenir.
   - Xorg icin `sun4i-drm` PrimaryGPU.
   - PanVK (Vulkan) bu GPU'da resmi degil, acilmaz. Donanim video cozme (cedrus) Debian ffmpeg/chromium'da yok;
     video CPU ile cozulur, GPU yalnizca goruntuler.
5. **Ag**: netplan renderer `NetworkManager` (panel WiFi menusu). Yeniden baslatinca IP degisebilir.
6. **Sudo** (istege bagli): `/etc/sudoers.d/90-<kullanici>-nopasswd` (visudo ile denetlenir).
7. **Otomatik giris** (istege bagli): `/etc/lightdm/lightdm.conf` `[Seat:*]`.
8. **Pi-Apps** (istege bagli, https://github.com/Botspot/pi-apps): resmi kurucu, normal kullanici olarak.
9. **Dil/bolge**: locale, saat dilimi, klavye; labwc icin `XKB_DEFAULT_LAYOUT`.

## Sorun giderme
- Control Centre ekrana sigmiyor: "Hakkinda" eklentisi apt gecmisindeki uzun imaj derleme komutunu basar
  (~2500 px). Betik eklentiyi `dpkg-divert` ile kapatir. Apt gunlugunu duzenleme.
- `eglinfo`'da `llvmpipe` satiri normaldir (yazilim "Device platform" aygiti). Olcut: `eglinfo -B -p gbm`,
  `es2_info`, `glxinfo -B` -> `Mali-G31 (Panfrost)`.
- Pi-Apps "MISSING Default Debian Repositories": guvenlik deposu `.../debian-security` olmali (betik duzeltir).
- Siyah ekran / oturum dongusu: SSH ile `sudo SESSION=rpd-x bash setup.sh --yes`; `journalctl -b -u lightdm`, `~/.xsession-errors`.
- Cizim yavas: yukaridaki olcutler `llvmpipe` gosteriyorsa 4. adimi kontrol et.
- WiFi yok: `lsmod | grep rtw88`, `rfkill list`, `dmesg | grep rtw`, `nmtui`.

## Kaynaklar
- https://github.com/raspberrypi-ui
- https://github.com/b1ack0p/rpios-look (amd64 icin; paketleri yeniden paketler. arm64'te gerek yok, depo dogrudan kullanilir)
