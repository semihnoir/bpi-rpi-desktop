#!/usr/bin/env bash
# Banana Pi M4 Berry + Armbian (Debian 13 trixie) -> Raspberry Pi OS masaustu.
#
#   sudo bash setup.sh            tum kurulum (tekrar calistirmak guvenlidir)
#   sudo bash setup.sh --dry-run  apt'nin ne kuracagini gosterir (depoyu ekler, paket kurmaz)
#   bash setup.sh --verify        yeniden baslattiktan sonra kontrol
#
# Ayarlar: TARGET_USER (varsayilan: sudo'yu calistiran), WIFI_COUNTRY (TR),
#          SESSION (rpd-labwc = Wayland, rpd-x = X11)
set -euo pipefail

WIFI_COUNTRY=${WIFI_COUNTRY:-TR}
SESSION=${SESSION:-rpd-labwc}
RPI_URL=http://archive.raspberrypi.com/debian
KEY_DEB=pool/main/r/raspberrypi-archive-keyring/raspberrypi-archive-keyring_2025.1+rpt1_all.deb
KEY_SHA256=2e727149d7acb8cc7f604e66d0049161039c8aa1eaf1175e54f9e69d963d60e4

PACKAGES=(
  # masaustu
  rpd-wayland-core rpd-wayland-extras rpd-x-core rpd-theme rpd-preferences pi-greeter
  pixtrix-theme pixtrix-icons rpd-wallpaper-trixie fonts-nunito-sans
  mousepad eom evince xarchiver galculator lxtask
  # Recommends kapali oldugu icin elle eklenenler (ayar araclari, ses, portal, fontlar)
  rpcc pipanel rc-gui raindrop rasputin rp-prefapps grim gui-screenshot
  pipewire-alsa fonts-liberation2 xdg-utils xdg-user-dirs upower
  chromium-sandbox chromium-l10n
  # GPU (Mesa bilerek Debian'dan gelir)
  libgl1-mesa-dri libegl-mesa0 libgles2 libgbm1 mesa-vulkan-drivers mesa-utils
  # uygulamalar
  chromium rpi-chromium-mods mpv
  # ag
  network-manager iw wireless-regdb rfkill
)

say()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mUYARI: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mHATA: %s\033[0m\n' "$*" >&2; exit 1; }

verify() {
  local ok=0
  check() { if eval "$2" >/dev/null 2>&1; then echo "[ OK ] $1"; else echo "[FAIL] $1"; ok=1; fi; }
  check "panfrost modulu yuklu"        'grep -q "^panfrost " /proc/modules'
  check "render dugumu var"            'test -e /dev/dri/renderD128'
  check "WiFi surucusu yuklu"          'grep -q "^rtw88_8821cu " /proc/modules'
  check "WiFi arayuzu var"             'ls -d /sys/class/net/*/wireless'
  check "rpd masaustu kurulu"          'dpkg -s rpd-wayland-core rpd-theme'
  check "chromium ve mpv kurulu"       'command -v chromium mpv'
  check "pi-apps kurulu"               'test -x "$HOME/pi-apps/gui"'
  check "sifresiz sudo"                'sudo -n true'
  check "otomatik giris ayarli"        'grep -q "^autologin-user=$(id -un)$" /etc/lightdm/lightdm.conf'
  check "lightdm calisiyor"            'systemctl is-active lightdm'
  # eglinfo'nun "Device platform" listesinde her zaman bir llvmpipe yedegi gorunur;
  # gercek uygulamalarin kullandigi GBM yuzeyine bak.
  check "OpenGL Panfrost kullaniyor"   'eglinfo -B -p gbm | grep -q "renderer: Mali.*Panfrost"'
  return $ok
}

[[ ${1:-} == --verify ]] && { verify; exit; }

[[ $EUID -eq 0 ]] || die "root gerekli: sudo bash $0"
TARGET_USER=${TARGET_USER:-${SUDO_USER:-}}
[[ -n $TARGET_USER && $TARGET_USER != root ]] || die "TARGET_USER=<kullanici> belirtin"
id "$TARGET_USER" >/dev/null 2>&1 || die "kullanici yok: $TARGET_USER"
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
# shellcheck disable=SC1091
. /etc/os-release
[[ $VERSION_CODENAME == trixie ]] || die "yalnizca Debian 13 trixie icin"
[[ $(dpkg --print-architecture) == arm64 ]] || die "yalnizca arm64 icin"

exec > >(tee -a /var/log/bpi-rpd-setup.log) 2>&1
export DEBIAN_FRONTEND=noninteractive
APT=(apt-get -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

add_rpi_repo() {
  say "Raspberry Pi apt deposu"
  local tmp; tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/key.deb" "$RPI_URL/$KEY_DEB"
  echo "$KEY_SHA256  $tmp/key.deb" | sha256sum -c - || die "anahtar paketinin ozeti uyusmuyor"
  dpkg -i "$tmp/key.deb"
  rm -rf "$tmp"
  cat > /etc/apt/sources.list.d/raspi.sources <<EOF
Types: deb
URIs: $RPI_URL
Suites: trixie
Components: main
Signed-By: /usr/share/keyrings/raspberrypi-archive-keyring.pgp
EOF
  # Cekirdek, firmware, Mesa ve sistem temeli asla RPi deposundan gelmesin.
  cat > /etc/apt/preferences.d/raspi-pin <<'EOF'
Package: *
Pin: origin archive.raspberrypi.com
Pin-Priority: 500

Package: src:mesa src:linux src:linux-* src:raspberrypi-firmware src:firmware-nonfree src:raspi-firmware src:rpi-eeprom src:ffmpeg src:libcamera src:pipewire src:systemd
Pin: origin archive.raspberrypi.com
Pin-Priority: -1
EOF
  "${APT[@]}" update
}

enable_wifi() {
  say "WiFi (RTL8821CU) blacklist'ten cikariliyor"
  # Not: armbian-bsp guncellemesi bu satiri geri getirebilir; betigi tekrar calistirin.
  [[ -f /etc/modprobe.d/8821cu.conf ]] &&
    sed -i -E 's/^[[:space:]]*blacklist[[:space:]]+rtw88_8821cu/# &/' /etc/modprobe.d/8821cu.conf
  # raspberrypi-sys-mods radyolari varsayilan olarak kapatir; geri ac.
  cat > /etc/modprobe.d/zz-bpi-wifi.conf <<EOF
options rfkill default_state=1
options cfg80211 ieee80211_regdom=$WIFI_COUNTRY
EOF
  modprobe rtw88_8821cu || warn "rtw88_8821cu simdi yuklenemedi; yeniden baslatmada denenecek"
  command -v rfkill >/dev/null && rfkill unblock wifi || true
}

install_packages() {
  say "Paketler kuruluyor (uzun surer)"
  # Recommends bilerek kapali: acik olunca 400+ fazladan paket, ilk acilis
  # sihirbazi ve Pi'ye ozel EEPROM araclari geliyor.
  "${APT[@]}" -o APT::Install-Recommends=false install -y "${PACKAGES[@]}"
}

fix_control_centre() {
  say "Control Centre: Hakkinda eklentisi kapatiliyor"
  # Eklenti, apt gecmisindeki upuzun imaj derleme komutunu tek satirda basip
  # pencereyi 2500 px'e genisletiyor. Geri almak: dpkg-divert --rename --remove <dosya>
  local f=/usr/lib/aarch64-linux-gnu/rpcc/librpcc_about.so
  dpkg-divert --list "$f" | grep -q . ||
    dpkg-divert --local --rename --divert /usr/lib/aarch64-linux-gnu/librpcc_about.so.disabled --add "$f"
}

fix_debian_security_url() {
  # Pi-Apps standart guvenlik deposu adresini bekler; Armbian kisa adresi yazar.
  [[ -f /etc/apt/sources.list.d/debian.sources ]] &&
    sed -i -E 's#^URIs: http://security\.debian\.org/?$#URIs: http://security.debian.org/debian-security#' /etc/apt/sources.list.d/debian.sources || true
}

setup_gpu() {
  say "GPU: Panfrost"
  echo panfrost > /etc/modules-load.d/panfrost.conf
  modprobe panfrost
  usermod -aG video,render,input "$TARGET_USER"

  # labwc-pi, Pi 4/5 olmayan kartlarda yazilim cizimine (pixman) duser; ez.
  local f
  for f in /etc/xdg/labwc/environment /etc/xdg/labwc-greeter/environment; do
    [[ -f $f ]] || continue
    sed -i '/^WLR_RENDERER=/d;/^WLR_DRM_FORCE_LIBLIFTOFF=/d' "$f"
    printf '\nWLR_RENDERER=gles2\nWLR_DRM_FORCE_LIBLIFTOFF=0\n' >> "$f"
  done

  # X11: ayni nedenle glamor'u kapatan RPi servisini devre disi birak.
  systemctl mask --now glamor-test.service rp1-test.service >/dev/null 2>&1 || true
  rm -f /usr/share/X11/xorg.conf.d/20-noglamor.conf
  mkdir -p /etc/X11/xorg.conf.d
  cat > /etc/X11/xorg.conf.d/20-sun4i-panfrost.conf <<'EOF'
Section "OutputClass"
  Identifier "sun4i"
  MatchDriver "sun4i-drm"
  Driver "modesetting"
  Option "PrimaryGPU" "true"
EndSection
EOF
  mkdir -p /etc/chromium.d
  cat > /etc/chromium.d/99-panfrost <<'EOF'
export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --ignore-gpu-blocklist --enable-gpu-rasterization --ozone-platform-hint=auto"
EOF
  mkdir -p /etc/mpv
  grep -qsx 'profile=fast' /etc/mpv/mpv.conf || printf 'vo=gpu\nprofile=fast\n' >> /etc/mpv/mpv.conf
}

setup_network() {
  say "Ag: NetworkManager (panel WiFi menusu icin; yeniden baslatinca devreye girer)"
  if [[ -d /etc/netplan ]]; then
    printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > /etc/netplan/99-network-manager.yaml
    chmod 600 /etc/netplan/99-network-manager.yaml
    netplan generate
  fi
  systemctl enable NetworkManager
  systemctl disable systemd-networkd-wait-online.service >/dev/null 2>&1 || true
}

setup_sudo() {
  say "Sifresiz sudo: $TARGET_USER"
  local f=/etc/sudoers.d/90-$TARGET_USER-nopasswd tmp
  tmp=$(mktemp)
  echo "$TARGET_USER ALL=(ALL:ALL) NOPASSWD: ALL" > "$tmp"
  visudo -cf "$tmp" >/dev/null || die "sudoers satiri gecersiz"
  install -m 440 -o root -g root "$tmp" "$f"
  rm -f "$tmp"
}

setup_autologin() {
  say "Otomatik giris ($SESSION)"
  local conf=/etc/lightdm/lightdm.conf greeter=pi-greeter-labwc
  [[ $SESSION == rpd-x ]] && greeter=pi-greeter-x
  sed -i -E '/^#?(autologin-user|autologin-session|user-session|greeter-session)=/d' "$conf"
  grep -qx '\[Seat:\*\]' "$conf" || printf '\n[Seat:*]\n' >> "$conf"
  sed -i "/^\[Seat:\*\]$/a autologin-user=$TARGET_USER\nautologin-session=$SESSION\nuser-session=$SESSION\ngreeter-session=$greeter" "$conf"
  echo /usr/sbin/lightdm > /etc/X11/default-display-manager
  systemctl enable lightdm
  systemctl set-default graphical.target
}

install_pi_apps() {
  say "Pi-Apps"
  if [[ -x $USER_HOME/pi-apps/gui ]]; then echo "zaten kurulu"; return; fi
  local tmp; tmp=$(mktemp -d); chmod 755 "$tmp"
  # Ag paketleri kurulurken DNS kisa sure kesilebiliyor.
  for _ in $(seq 30); do getent hosts github.com >/dev/null && break; sleep 2; done
  curl -fsSL -o "$tmp/install" https://raw.githubusercontent.com/Botspot/pi-apps/master/install
  chmod 644 "$tmp/install"
  runuser -l "$TARGET_USER" -c "bash '$tmp/install'" || warn "Pi-Apps kurulumu basarisiz; masaustunden tekrar deneyin"
  rm -rf "$tmp"
}

fix_debian_security_url
add_rpi_repo
if [[ ${1:-} == --dry-run ]]; then
  apt-get -o APT::Install-Recommends=false install -s "${PACKAGES[@]}"
  exit 0
fi
install_packages
fix_control_centre
enable_wifi
setup_gpu
setup_network
setup_sudo
setup_autologin
install_pi_apps
say "Initramfs guncelleniyor"
update-initramfs -u
say "Bitti. Simdi: sudo reboot  -> sonra: bash setup.sh --verify"
