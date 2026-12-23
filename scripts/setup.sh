#!/usr/bin/env bash
# Banana Pi M4 Berry + Armbian (Debian 13 trixie) -> Raspberry Pi OS desktop / masaustu.
#
#   sudo bash setup.sh            interactive install / etkilesimli kurulum
#   sudo bash setup.sh --yes      no questions / soru sormaz
#   sudo bash setup.sh --dry-run  simulate apt (adds the RPi repo) / apt simulasyonu
#   bash setup.sh --verify        check after reboot / yeniden baslattiktan sonra kontrol
#
# Variables (skip the matching question / ilgili soruyu atlar):
#   SCRIPT_LANG=en|tr   LOCALE=tr_TR.UTF-8   TIMEZONE=Europe/Istanbul   KEYBOARD=tr
#   WIFI_COUNTRY=TR     SESSION=rpd-labwc|rpd-x
#   AUTOLOGIN=yes|no    NOPASSWD_SUDO=yes|no   PI_APPS=yes|no   TARGET_USER=<name>
set -euo pipefail
# Under tr_TR the letter I falls outside [A-Z] and "i" upper-cases to a dotted I,
# which broke values such as Europe/Istanbul. Run in a neutral locale.
export LC_ALL=C.UTF-8

RPI_URL=http://archive.raspberrypi.com/debian
KEY_DEB=pool/main/r/raspberrypi-archive-keyring/raspberrypi-archive-keyring_2025.1+rpt1_all.deb
KEY_SHA256=2e727149d7acb8cc7f604e66d0049161039c8aa1eaf1175e54f9e69d963d60e4
PI_APPS_REPO=https://github.com/Botspot/pi-apps
PI_APPS_INSTALLER=https://raw.githubusercontent.com/Botspot/pi-apps/master/install
CONF=${CONF:-/etc/bpi-rpi-setup.conf}
SETTINGS=(SCRIPT_LANG TARGET_USER LOCALE TIMEZONE KEYBOARD WIFI_COUNTRY SESSION AUTOLOGIN NOPASSWD_SUDO PI_APPS)

PACKAGES=(
  # desktop / masaustu
  rpd-wayland-core rpd-wayland-extras rpd-x-core rpd-theme rpd-preferences pi-greeter
  pixtrix-theme pixtrix-icons rpd-wallpaper-trixie fonts-nunito-sans
  mousepad eom evince xarchiver galculator lxtask
  # added by hand because Recommends is off / Recommends kapali oldugu icin elle
  rpcc pipanel rc-gui raindrop rasputin rp-prefapps grim gui-screenshot
  pipewire-alsa fonts-liberation2 xdg-utils xdg-user-dirs upower
  chromium-sandbox chromium-l10n
  # language and keyboard / dil ve klavye
  locales tzdata keyboard-configuration
  # GPU (Mesa comes from Debian on purpose / bilerek Debian'dan)
  libgl1-mesa-dri libegl-mesa0 libgles2 libgbm1 mesa-vulkan-drivers mesa-utils
  # applications / uygulamalar
  chromium rpi-chromium-mods mpv
  # network / ag
  network-manager iw wireless-regdb rfkill
)

# t "english" "turkce"
t()    { if [[ ${SCRIPT_LANG:-en} == tr ]]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
say()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m%s: %s\033[0m\n' "$(t WARNING UYARI)" "$*" >&2; }
die()  { printf '\033[1;31m%s: %s\033[0m\n' "$(t ERROR HATA)" "$*" >&2; exit 1; }

# ---------------------------------------------------------------- settings ----

# Saved choices fill only what the environment did not set. The file is parsed,
# not sourced.
load_config() {
  [[ -r $CONF ]] || return 0
  local key value
  while IFS='=' read -r key value; do
    [[ " ${SETTINGS[*]} " == *" $key "* ]] || continue
    [[ -n ${!key:-} ]] || printf -v "$key" '%s' "$value"
  done < "$CONF"
}

save_config() {
  local key
  for key in "${SETTINGS[@]}"; do printf '%s=%s\n' "$key" "${!key}"; done > "$CONF"
  chmod 644 "$CONF"
}

valid() {
  case $1 in
    SCRIPT_LANG)   [[ $2 == en || $2 == tr ]] ;;
    LOCALE)        [[ $2 == C.UTF-8 || $2 =~ ^[a-z]{2,3}_[A-Z]{2}\.UTF-8(@[a-z]+)?$ ]] &&
                   { [[ $2 == C.UTF-8 || ! -f /usr/share/i18n/SUPPORTED ]] ||
                     grep -qxF "$2 UTF-8" /usr/share/i18n/SUPPORTED; } ;;
    TIMEZONE)      [[ $2 =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ ]] &&
                   { [[ ! -d /usr/share/zoneinfo ]] || [[ -f /usr/share/zoneinfo/$2 ]]; } ;;
    KEYBOARD)      [[ $2 =~ ^[a-z]{2,8}(,[a-z]{2,8})*$ ]] ;;
    WIFI_COUNTRY)  [[ $2 =~ ^[A-Z]{2}$ ]] ;;
    SESSION)       [[ $2 == rpd-labwc || $2 == rpd-x ]] ;;
    AUTOLOGIN|NOPASSWD_SUDO|PI_APPS) [[ $2 == yes || $2 == no ]] ;;
    *) return 1 ;;
  esac
}

# Turns what the user typed into the stored form.
normalize() {
  local v=$2
  case $1 in
    LOCALE)       [[ $v == *.* || -z $v ]] || v=$v.UTF-8; v=${v/.utf8/.UTF-8} ;;
    WIFI_COUNTRY) v=${v^^} ;;
    SESSION)      case $v in 1) v=rpd-labwc ;; 2) v=rpd-x ;; esac ;;
    SCRIPT_LANG)  case $v in 1) v=en ;; 2) v=tr ;; esac ;;
    AUTOLOGIN|NOPASSWD_SUDO|PI_APPS)
      case ${v,,} in y|yes|e|evet) v=yes ;; n|no|h|hayir|hayır) v=no ;; esac ;;
  esac
  printf '%s' "$v"
}

# ask VARIABLE default "question"
# A value from the environment is used as is. Saved values become the default.
ask() {
  local key=$1 default=$2 question=$3 answer
  if [[ " $FROM_ENV " == *" $key "* ]]; then
    valid "$key" "${!key}" || die "$(t 'invalid value' 'gecersiz deger'): $key=${!key}"
    return 0
  fi
  default=${!key:-$default}
  if (( ! INTERACTIVE )); then
    valid "$key" "$default" || die "$(t 'invalid value' 'gecersiz deger'): $key=$default"
    printf -v "$key" '%s' "$default"
    return 0
  fi
  while true; do
    printf '%s [%s]: ' "$question" "$default" >&2
    IFS= read -r answer || die "$(t 'input closed' 'girdi kapandi')"
    answer=$(normalize "$key" "${answer:-$default}")
    valid "$key" "$answer" && break
    warn "$(t 'invalid value, try again' 'gecersiz deger, tekrar deneyin'): $answer"
  done
  printf -v "$key" '%s' "$answer"
}

current_locale()   { local v; v=$(sed -n 's/^LANG=//p' /etc/default/locale 2>/dev/null | tr -d '"' | tail -1); v=${v/.utf8/.UTF-8}; valid LOCALE "$v" && echo "$v" || echo C.UTF-8; }
current_timezone() { local v; v=$(cat /etc/timezone 2>/dev/null || true); valid TIMEZONE "$v" && echo "$v" || echo Etc/UTC; }
current_keyboard() { local v; v=$(sed -n 's/^XKBLAYOUT=//p' /etc/default/keyboard 2>/dev/null | tr -d '"' | tail -1); valid KEYBOARD "$v" && echo "$v" || echo us; }
country_of()       { awk -v tz="$1" '$3 == tz { print $1; exit }' /usr/share/zoneinfo/zone.tab 2>/dev/null || true; }

gather_config() {
  local key d_locale d_tz d_kbd d_country d_lang=en
  FROM_ENV=""
  for key in "${SETTINGS[@]}"; do [[ -z ${!key:-} ]] || FROM_ENV+=" $key"; done
  load_config
  [[ ${LANG:-} != tr* ]] || d_lang=tr

  ask SCRIPT_LANG "$d_lang" "Language / Dil  (1: English, 2: Turkce)"

  if [[ $SCRIPT_LANG == tr ]] && (( INTERACTIVE )); then
    d_locale=tr_TR.UTF-8 d_tz=Europe/Istanbul d_kbd=tr
  else
    d_locale=$(current_locale) d_tz=$(current_timezone) d_kbd=$(current_keyboard)
  fi

  (( ! INTERACTIVE )) || say "$(t 'Language and region (Enter keeps the value in brackets)' 'Dil ve bolge (Enter koseli parantezdeki degeri secer)')"
  ask LOCALE "$d_locale" "$(t 'System language (e.g. en_US, en_GB, de_DE, tr_TR)' 'Sistem dili (orn. tr_TR, en_US, de_DE)')"
  ask TIMEZONE "$d_tz" "$(t 'Time zone (e.g. Europe/London)' 'Saat dilimi (orn. Europe/Istanbul)')"
  ask KEYBOARD "$d_kbd" "$(t 'Keyboard layout (e.g. us, gb, de, tr)' 'Klavye duzeni (orn. tr, us, de)')"
  d_country=$(country_of "$TIMEZONE")
  ask WIFI_COUNTRY "${d_country:-TR}" "$(t 'WiFi country code' 'WiFi ulke kodu')"

  (( ! INTERACTIVE )) || say "$(t 'Desktop and security' 'Masaustu ve guvenlik')"
  ask SESSION rpd-labwc "$(t 'Session (1: rpd-labwc/Wayland, 2: rpd-x/X11)' 'Oturum (1: rpd-labwc/Wayland, 2: rpd-x/X11)')"
  ask AUTOLOGIN yes "$(t 'Log in automatically, without a password? (yes/no)' 'Sifre sormadan otomatik giris? (evet/hayir)')"
  ask NOPASSWD_SUDO yes "$(t 'Passwordless sudo? Any program of this user can become root (yes/no)' 'Sifresiz sudo? Bu kullanicinin her programi root olabilir (evet/hayir)')"

  if (( INTERACTIVE )); then
    say "$(t 'Third-party software' 'Ucuncu taraf yazilim')"
    echo "Pi-Apps: $PI_APPS_REPO" >&2
    echo "$(t 'Installer' 'Kurucu'): $PI_APPS_INSTALLER" >&2
  fi
  ask PI_APPS yes "$(t 'Install Pi-Apps? (yes/no)' 'Pi-Apps kurulsun mu? (evet/hayir)')"
}

show_config() {
  say "$(t 'Selected settings' 'Secilen ayarlar')"
  local key
  for key in "${SETTINGS[@]}"; do printf '  %-14s %s\n' "$key" "${!key}"; done
  printf '  %s:\n    %s\n' "$(t 'Third-party sources' 'Ucuncu taraf kaynaklar')" "$RPI_URL"
  [[ $PI_APPS == no ]] || printf '    %s\n' "$PI_APPS_REPO"
}

confirm() {
  (( INTERACTIVE )) || return 0
  local answer
  printf '%s ' "$(t 'Continue? [Y/n]' 'Devam edilsin mi? [E/h]')" >&2
  IFS= read -r answer || die "$(t 'input closed' 'girdi kapandi')"
  [[ ${answer,,} == @(|y|yes|e|evet) ]] || die "$(t 'cancelled, nothing was changed' 'iptal edildi, hicbir sey degistirilmedi')"
}

# ------------------------------------------------------------------ verify ----

verify() {
  load_config
  SCRIPT_LANG=${SCRIPT_LANG:-en}
  local ok=0 user=${TARGET_USER:-$(id -un)} home
  home=$(getent passwd "$user" | cut -d: -f6)
  check() { if eval "$2" >/dev/null 2>&1; then echo "[ OK ] $1"; else echo "[FAIL] $1"; ok=1; fi; }
  check "$(t 'panfrost module loaded' 'panfrost modulu yuklu')"   'grep -q "^panfrost " /proc/modules'
  check "$(t 'render node present' 'render dugumu var')"          'test -e /dev/dri/renderD128'
  check "$(t 'WiFi driver loaded' 'WiFi surucusu yuklu')"         'grep -q "^rtw88_8821cu " /proc/modules'
  check "$(t 'WiFi interface present' 'WiFi arayuzu var')"        'ls -d /sys/class/net/*/wireless'
  check "$(t 'rpd desktop installed' 'rpd masaustu kurulu')"      'dpkg -s rpd-wayland-core rpd-theme'
  check "$(t 'chromium and mpv installed' 'chromium ve mpv kurulu')" 'command -v chromium mpv'
  check "$(t 'lightdm running' 'lightdm calisiyor')"              'systemctl is-active lightdm'
  # eglinfo always lists an llvmpipe fallback under "Device platform"; check GBM.
  check "$(t 'OpenGL uses Panfrost' 'OpenGL Panfrost kullaniyor')" 'eglinfo -B -p gbm | grep -q "renderer: Mali.*Panfrost"'
  [[ -z ${LOCALE:-} ]]   || check "$(t 'system language' 'sistem dili'): $LOCALE"  'grep -q "^LANG=$LOCALE$" /etc/default/locale'
  [[ -z ${TIMEZONE:-} ]] || check "$(t 'time zone' 'saat dilimi'): $TIMEZONE"      'test "$(timedatectl show -p Timezone --value)" = "$TIMEZONE"'
  [[ -z ${KEYBOARD:-} ]] || check "$(t 'keyboard' 'klavye'): $KEYBOARD"            'grep -q "^XKBLAYOUT=\"\?$KEYBOARD\"\?$" /etc/default/keyboard'
  [[ ${PI_APPS:-yes} == no ]]       || check "$(t 'Pi-Apps installed' 'Pi-Apps kurulu')" 'test -x "$home/pi-apps/gui"'
  [[ ${NOPASSWD_SUDO:-yes} == no ]] || check "$(t 'passwordless sudo' 'sifresiz sudo')"  'sudo -n true'
  [[ ${AUTOLOGIN:-yes} == no ]]     || check "$(t 'autologin set' 'otomatik giris ayarli')" 'grep -q "^autologin-user=$user$" /etc/lightdm/lightdm.conf'
  return $ok
}

# ------------------------------------------------------------------- steps ----

add_rpi_repo() {
  say "$(t 'Raspberry Pi apt repository' 'Raspberry Pi apt deposu'): $RPI_URL"
  local tmp; tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/key.deb" "$RPI_URL/$KEY_DEB"
  echo "$KEY_SHA256  $tmp/key.deb" | sha256sum -c - ||
    die "$(t 'keyring package checksum mismatch' 'anahtar paketinin ozeti uyusmuyor')"
  dpkg -i "$tmp/key.deb"
  rm -rf "$tmp"
  cat > /etc/apt/sources.list.d/raspi.sources <<EOF
Types: deb
URIs: $RPI_URL
Suites: trixie
Components: main
Signed-By: /usr/share/keyrings/raspberrypi-archive-keyring.pgp
EOF
  # Kernel, firmware, Mesa and the base system never come from the RPi repo.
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
  say "$(t 'WiFi (RTL8821CU): removing the blacklist' 'WiFi (RTL8821CU): blacklist kaldiriliyor')"
  # An armbian-bsp update may bring the line back; run the script again.
  [[ -f /etc/modprobe.d/8821cu.conf ]] &&
    sed -i -E 's/^[[:space:]]*blacklist[[:space:]]+rtw88_8821cu/# &/' /etc/modprobe.d/8821cu.conf
  # raspberrypi-sys-mods turns radios off by default; turn them back on.
  cat > /etc/modprobe.d/zz-bpi-wifi.conf <<EOF
options rfkill default_state=1
options cfg80211 ieee80211_regdom=$WIFI_COUNTRY
EOF
  modprobe rtw88_8821cu ||
    warn "$(t 'rtw88_8821cu did not load; it will be retried at boot' 'rtw88_8821cu simdi yuklenemedi; acilista denenecek')"
  command -v rfkill >/dev/null && rfkill unblock wifi || true
}

install_packages() {
  say "$(t 'Installing packages (takes a while)' 'Paketler kuruluyor (uzun surer)')"
  # Recommends off on purpose: otherwise 400+ extra packages, a first-run wizard
  # and Pi-only EEPROM tools arrive.
  "${APT[@]}" -o APT::Install-Recommends=false install -y "${PACKAGES[@]}"
}

setup_region() {
  say "$(t 'Language, time zone, keyboard' 'Dil, saat dilimi, klavye'): $LOCALE, $TIMEZONE, $KEYBOARD"
  # The package list is installed now, so these checks are complete.
  valid LOCALE "$LOCALE"     || die "$(t 'unknown locale' 'bilinmeyen dil'): $LOCALE"
  valid TIMEZONE "$TIMEZONE" || die "$(t 'unknown time zone' 'bilinmeyen saat dilimi'): $TIMEZONE"
  if [[ $LOCALE != C.UTF-8 ]]; then
    sed -i -E "s|^#[[:space:]]*($LOCALE UTF-8)|\1|" /etc/locale.gen
    grep -qxF "$LOCALE UTF-8" /etc/locale.gen || echo "$LOCALE UTF-8" >> /etc/locale.gen
    locale-gen
  fi
  update-locale LANG="$LOCALE" LANGUAGE=
  timedatectl set-timezone "$TIMEZONE"

  local f=/etc/default/keyboard variant=""
  [[ $(current_keyboard) != "$KEYBOARD" ]] ||
    variant=$(sed -n 's/^XKBVARIANT=//p' "$f" 2>/dev/null | tr -d '"')
  touch "$f"
  sed -i '/^XKBLAYOUT=/d;/^XKBVARIANT=/d' "$f"
  printf 'XKBLAYOUT="%s"\nXKBVARIANT="%s"\n' "$KEYBOARD" "$variant" >> "$f"
  # labwc (Wayland) does not read /etc/default/keyboard.
  for f in /etc/xdg/labwc/environment /etc/xdg/labwc-greeter/environment; do
    [[ -f $f ]] || continue
    sed -i '/^XKB_DEFAULT_LAYOUT=/d;/^XKB_DEFAULT_VARIANT=/d' "$f"
    printf '\nXKB_DEFAULT_LAYOUT=%s\nXKB_DEFAULT_VARIANT=%s\n' "$KEYBOARD" "$variant" >> "$f"
  done
}

fix_control_centre() {
  say "$(t 'Control Centre: disabling the About plugin' 'Control Centre: Hakkinda eklentisi kapatiliyor')"
  # It prints the very long image build command from the apt history on one line
  # and widens the window to 2500 px. Undo: dpkg-divert --rename --remove <file>
  local f=/usr/lib/aarch64-linux-gnu/rpcc/librpcc_about.so
  dpkg-divert --list "$f" | grep -q . ||
    dpkg-divert --local --rename --divert /usr/lib/aarch64-linux-gnu/librpcc_about.so.disabled --add "$f"
}

fix_debian_security_url() {
  # Pi-Apps expects the standard security URL; Armbian writes the short one.
  [[ -f /etc/apt/sources.list.d/debian.sources ]] &&
    sed -i -E 's#^URIs: http://security\.debian\.org/?$#URIs: http://security.debian.org/debian-security#' /etc/apt/sources.list.d/debian.sources || true
}

setup_gpu() {
  say "GPU: Panfrost"
  echo panfrost > /etc/modules-load.d/panfrost.conf
  modprobe panfrost
  usermod -aG video,render,input "$TARGET_USER"

  # labwc-pi falls back to software rendering (pixman) on non Pi 4/5 boards.
  local f
  for f in /etc/xdg/labwc/environment /etc/xdg/labwc-greeter/environment; do
    [[ -f $f ]] || continue
    sed -i '/^WLR_RENDERER=/d;/^WLR_DRM_FORCE_LIBLIFTOFF=/d' "$f"
    printf '\nWLR_RENDERER=gles2\nWLR_DRM_FORCE_LIBLIFTOFF=0\n' >> "$f"
  done

  # X11: disable the RPi service that turns glamor off for the same reason.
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
  say "$(t 'Network: NetworkManager (for the panel WiFi menu; active after reboot)' 'Ag: NetworkManager (panel WiFi menusu icin; yeniden baslatinca devreye girer)')"
  if [[ -d /etc/netplan ]]; then
    printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > /etc/netplan/99-network-manager.yaml
    chmod 600 /etc/netplan/99-network-manager.yaml
    netplan generate
  fi
  systemctl enable NetworkManager
  systemctl disable systemd-networkd-wait-online.service >/dev/null 2>&1 || true
}

setup_sudo() {
  # sudo ignores files in sudoers.d whose name contains a dot.
  local f=/etc/sudoers.d/90-${TARGET_USER//./_}-nopasswd tmp
  if [[ $NOPASSWD_SUDO == no ]]; then
    say "$(t 'sudo will ask for a password' 'sudo sifre soracak')"
    rm -f "$f"  # only the rule this script created
    return 0
  fi
  say "$(t 'Passwordless sudo' 'Sifresiz sudo'): $TARGET_USER"
  tmp=$(mktemp)
  echo "$TARGET_USER ALL=(ALL:ALL) NOPASSWD: ALL" > "$tmp"
  visudo -cf "$tmp" >/dev/null || die "$(t 'invalid sudoers line' 'sudoers satiri gecersiz')"
  install -m 440 -o root -g root "$tmp" "$f"
  rm -f "$tmp"
}

setup_login() {
  say "$(t 'Login screen' 'Giris ekrani'): $SESSION, autologin=$AUTOLOGIN"
  local conf=/etc/lightdm/lightdm.conf greeter=pi-greeter-labwc lines
  [[ $SESSION == rpd-x ]] && greeter=pi-greeter-x
  sed -i -E '/^#?(autologin-user|autologin-session|user-session|greeter-session)=/d' "$conf"
  grep -qx '\[Seat:\*\]' "$conf" || printf '\n[Seat:*]\n' >> "$conf"
  lines="user-session=$SESSION\ngreeter-session=$greeter"
  [[ $AUTOLOGIN == no ]] || lines="autologin-user=$TARGET_USER\nautologin-session=$SESSION\n$lines"
  sed -i "/^\[Seat:\*\]$/a $lines" "$conf"
  echo /usr/sbin/lightdm > /etc/X11/default-display-manager
  systemctl enable lightdm
  systemctl set-default graphical.target
}

install_pi_apps() {
  [[ $PI_APPS == yes ]] || return 0
  say "Pi-Apps: $PI_APPS_REPO"
  if [[ -x $USER_HOME/pi-apps/gui ]]; then echo "$(t 'already installed' 'zaten kurulu')"; return; fi
  local tmp; tmp=$(mktemp -d); chmod 755 "$tmp"
  # DNS can drop briefly while network packages are being installed.
  for _ in $(seq 30); do getent hosts github.com >/dev/null && break; sleep 2; done
  curl -fsSL -o "$tmp/install" "$PI_APPS_INSTALLER"
  chmod 644 "$tmp/install"
  runuser -l "$TARGET_USER" -c "bash '$tmp/install'" ||
    warn "$(t 'Pi-Apps installation failed; retry from the desktop' 'Pi-Apps kurulumu basarisiz; masaustunden tekrar deneyin')"
  rm -rf "$tmp"
}

# -------------------------------------------------------------------- main ----

usage() { sed -n '2,13s/^# \{0,1\}//p' "$0"; }

main() {
  local mode=install arg
  INTERACTIVE=0
  [[ -t 0 && -t 2 ]] && INTERACTIVE=1
  for arg in "$@"; do
    case $arg in
      --yes|-y)  INTERACTIVE=0 ;;
      --dry-run) mode=dry-run ;;
      --verify)  mode=verify ;;
      --help|-h) usage; return 0 ;;
      *) die "unknown option / bilinmeyen secenek: $arg" ;;
    esac
  done
  if [[ $mode == verify ]]; then verify; return; fi

  [[ $EUID -eq 0 ]] || die "root required / root gerekli: sudo bash $0"
  # Under sudo the saved user must not win over the one running the script.
  TARGET_USER=${TARGET_USER:-${SUDO_USER:-}}
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ $VERSION_CODENAME == trixie ]] || die "Debian 13 trixie only / yalnizca Debian 13 trixie"
  [[ $(dpkg --print-architecture) == arm64 ]] || die "arm64 only / yalnizca arm64"

  gather_config
  [[ -n $TARGET_USER && $TARGET_USER != root ]] || die "$(t 'set TARGET_USER=<name>' 'TARGET_USER=<kullanici> belirtin')"
  id "$TARGET_USER" >/dev/null 2>&1 || die "$(t 'no such user' 'kullanici yok'): $TARGET_USER"
  USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
  show_config
  confirm

  exec > >(tee -a /var/log/bpi-rpi-setup.log) 2>&1
  show_config
  export DEBIAN_FRONTEND=noninteractive
  APT=(apt-get -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

  fix_debian_security_url
  add_rpi_repo
  if [[ $mode == dry-run ]]; then
    apt-get -o APT::Install-Recommends=false install -s "${PACKAGES[@]}"
    return 0
  fi
  save_config
  install_packages
  setup_region
  fix_control_centre
  enable_wifi
  setup_gpu
  setup_network
  setup_sudo
  setup_login
  install_pi_apps
  say "$(t 'Updating the initramfs' 'Initramfs guncelleniyor')"
  update-initramfs -u
  say "$(t 'Done. Now: sudo reboot  -> then: bash scripts/setup.sh --verify' 'Bitti. Simdi: sudo reboot  -> sonra: bash scripts/setup.sh --verify')"
}

[[ ${BASH_SOURCE[0]} != "$0" ]] || main "$@"
