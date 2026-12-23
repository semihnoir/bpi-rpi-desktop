# bpi-rpd-desktop

[English](README.md) | **Türkçe**

**Banana Pi M4 Berry** üzerindeki minimal Armbian kurulumunu tek bir script ile **Raspberry Pi OS masaüstüne** dönüştürür: orijinal RPi paneli, teması ve ayar araçları; GPU hızlandırma, WiFi, Chromium, mpv ve Pi-Apps ile birlikte.

| | |
|---|---|
| Kart | Banana Pi M4 Berry (Allwinner H618, Mali-G31, RTL8821CU WiFi) |
| İmaj | [Armbian Trixie current minimal](https://dl.armbian.com/bananapim4berry/Trixie_current_minimal) |
| Temel sistem | Debian 13 "trixie", arm64 |
| Oturum | `rpd-labwc` (Wayland, varsayılan) veya `rpd-x` (X11) |

Bu bir topluluk scriptidir; Raspberry Pi, Banana Pi veya Armbian ile resmi bir bağı yoktur.

## Çalıştırmadan önce

Script kişisel bir masaüstü kartı için yazıldı ve şu tercihleri bilerek yapıyor:

- Kullanıcınıza **şifresiz sudo** verilir. O kullanıcıyla çalışan her program root olabilir.
- Masaüstüne **otomatik giriş** yapılır. Karta fiziksel erişimi olan herkes oturumunuzu kullanabilir.
- **Üçüncü taraf bir apt deposu** (`archive.raspberrypi.com`) eklenir.
- **Pi-Apps** resmi kurucusuyla, `master` dalından indirilerek kurulur (sürüm veya özet sabitlenmez).
- **Ağ yönetimi NetworkManager'a geçer**; yeniden başlatmadan sonra kartın IP adresi değişebilir.

Kaldırma scripti yoktur. Geri alınacakları [değiştirilen dosyalar](#değiştirilen-dosyalar) tablosunda bulabilirsiniz; temiz dönüşün yolu imajı yeniden yazmaktır.

## Kurulum

1. Armbian imajını microSD karta yazın, kartı açın ve normal bir kullanıcı oluşturmak dahil Armbian'ın ilk açılış kurulumunu tamamlayın.
2. **Ethernet** bağlayın. Stok imajda WiFi, script çalışana kadar çalışmaz.
3. Çalıştırın:

```bash
sudo apt update && sudo apt install -y git curl
git clone <repo-url> bpi-rpd-desktop
cd bpi-rpd-desktop
sudo bash scripts/setup.sh --dry-run   # isteğe bağlı: paket kurulumunu simüle eder
sudo bash scripts/setup.sh
sudo reboot
```

4. Yeniden başlatmadan sonra aynı kullanıcıyla (kartın başında veya SSH ile) kontrol edin:

```bash
bash scripts/setup.sh --verify
```

Scripti tekrar çalıştırmak güvenlidir. Günlüğü `/var/log/bpi-rpd-setup.log` dosyasındadır.

`--dry-run` tamamen salt okunur değildir: Debian güvenlik adresini düzeltir, RPi anahtar paketini kurar, depo ve pin dosyalarını ekler ve `apt update` çalıştırır. Masaüstü paketlerinin hiçbirini kurmaz.

### Ayarlar

| Değişken | Varsayılan | Anlamı |
|---|---|---|
| `TARGET_USER` | `sudo` komutunu çalıştıran | Masaüstü, otomatik giriş ve sudo kuralı kime uygulanacak |
| `WIFI_COUNTRY` | `TR` | Kablosuz ülke kodu |
| `SESSION` | `rpd-labwc` | `rpd-labwc` (Wayland) veya `rpd-x` (X11) |

```bash
sudo WIFI_COUNTRY=DE SESSION=rpd-x bash scripts/setup.sh
```

## Neler kuruluyor

Tüm paketler **Recommends kapalı** kurulur. Açık olunca apt 400'den fazla ek paket, ilk açılış sihirbazı ve Pi'ye özel EEPROM araçlarını da getiriyor. Bu yolla gelecek olan gerekli paketler listeye tek tek eklendi.

| Grup | Paketler |
|---|---|
| Masaüstü | `rpd-wayland-core` `rpd-wayland-extras` `rpd-x-core` `rpd-theme` `rpd-preferences` `pi-greeter` |
| Görünüm | `pixtrix-theme` `pixtrix-icons` `rpd-wallpaper-trixie` `fonts-nunito-sans` |
| Donatılar | `mousepad` `eom` `evince` `xarchiver` `galculator` `lxtask` |
| Ayar araçları | `rpcc` `pipanel` `rc-gui` `raindrop` `rasputin` `rp-prefapps` `grim` `gui-screenshot` |
| Ses, font, masaüstü bütünleşmesi | `pipewire-alsa` `fonts-liberation2` `xdg-utils` `xdg-user-dirs` `upower` |
| GPU (Mesa, Debian'dan) | `libgl1-mesa-dri` `libegl-mesa0` `libgles2` `libgbm1` `mesa-vulkan-drivers` `mesa-utils` |
| Uygulamalar | `chromium` `chromium-sandbox` `chromium-l10n` `rpi-chromium-mods` `mpv` |
| Ağ | `network-manager` `iw` `wireless-regdb` `rfkill` |
| apt dışından | [Pi-Apps](https://github.com/Botspot/pi-apps) |

## Sorunlar ve çözümleri

Raspberry Pi'nin masaüstü paketleri Raspberry Pi donanımı varsayar; Armbian'ın da engel olan birkaç tercihi vardır. Aşağıda neyin bozulduğu ve scriptin nasıl çözdüğü anlatılıyor.

### 1. RPi deposu sistemin yerine geçmemeli

**Sorun:** `archive.raspberrypi.com` Mesa, çekirdek, firmware, ffmpeg, systemd ve pipewire paketleri de sunar. RPi'nin Mesa'sı VideoCore içindir; RPi çekirdeği veya firmware'i bir Allwinner kartta işe yaramaz.

**Çözüm:** `/etc/apt/preferences.d/raspi-pin` depoya 500 önceliği, `mesa`, `linux*`, `raspberrypi-firmware`, `firmware-nonfree`, `raspi-firmware`, `rpi-eeprom`, `ffmpeg`, `libcamera`, `pipewire` ve `systemd` kaynak paketlerine ise `-1` (asla kurma) verir. `libdrm` bilerek **engellenmez**, çünkü RPi'nin wlroots'u yeni `libdrm2` ister.

Deponun anahtar paketi indirilir ve kurulmadan önce script içindeki sabit SHA-256 özetiyle doğrulanır.

### 2. WiFi çalışmıyor

**Sorun:** WiFi çipi USB RTL8821CU'dur (`0bda:c820`). Armbian'ın kart destek paketi, çekirdek sürücüsü `rtw88_8821cu`'yu `/etc/modprobe.d/8821cu.conf` içinde kara listeye alır. Üstüne, masaüstüyle gelen `raspberrypi-sys-mods` `rfkill default_state=0` yazarak radyoları kapalı bırakır.

**Çözüm:** Kara liste satırı yorum satırı yapılır. `/etc/modprobe.d/zz-bpi-wifi.conf` `rfkill default_state=1` ve ülke kodunu ayarlar. `zz-` öneki dosyanın en son okunup baskın gelmesini sağlar.

**Not:** `armbian-bsp` güncellemesi kara listeyi geri getirebilir. WiFi kaybolursa scripti tekrar çalıştırın.

### 3. Masaüstü CPU ile çiziliyor (Wayland)

**Sorun:** `labwc-pi`, Pi 4 veya Pi 5 olmayan her kartta yazılım çizicisini (`WLR_RENDERER=pixman`) seçer.

**Çözüm:** `/etc/xdg/labwc/environment` ve `/etc/xdg/labwc-greeter/environment` dosyalarına `WLR_RENDERER=gles2` ve `WLR_DRM_FORCE_LIBLIFTOFF=0` yazılır. `panfrost` modülü açılışta yüklenir ve kullanıcı `video`, `render`, `input` gruplarına eklenir.

### 4. X11'de GPU hızlandırma yok

**Sorun:** `glamor-test.service` yine "Pi değil" gerekçesiyle glamor'u kapatır. Ayrıca kartta iki DRM aygıtı vardır: görüntü çıkışı (`sun4i-drm`, `card0`) ve GPU (`panfrost`, `card1` / `renderD128`); Xorg'a bunları nasıl kuracağını söylemek gerekir.

**Çözüm:** `glamor-test.service` ve `rp1-test.service` maskelenir, `20-noglamor.conf` silinir, `/etc/X11/xorg.conf.d/20-sun4i-panfrost.conf` `sun4i-drm`'i `modesetting` sürücüsüyle birincil GPU yapar.

### 5. Chromium ve mpv varsayılanları temkinli

**Çözüm:** `/etc/chromium.d/99-panfrost` `--ignore-gpu-blocklist --enable-gpu-rasterization --ozone-platform-hint=auto` bayraklarını ekler. `/etc/mpv/mpv.conf` dosyasına `vo=gpu` ve `profile=fast` yazılır.

### 6. Control Centre ekrana sığmıyor

**Sorun:** "Hakkında" eklentisi apt geçmişindeki çok uzun imaj derleme komutunu tek satırda basar ve pencere yaklaşık 2500 px'e genişler.

**Çözüm:** `librpcc_about.so` eklentisi `dpkg-divert` ile kenara alınır; böylece paket güncellemesi onu geri getirmez. Geri almak için:

```bash
sudo dpkg-divert --rename --remove /usr/lib/aarch64-linux-gnu/rpcc/librpcc_about.so
```

### 7. Pi-Apps "MISSING Default Debian Repositories" diyor

**Sorun:** Armbian, Debian güvenlik deposunu `http://security.debian.org/` olarak yazar. Pi-Apps standart biçimi bekler.

**Çözüm:** `/etc/apt/sources.list.d/debian.sources` içindeki adres `http://security.debian.org/debian-security` yapılır.

### 8. Paneldeki WiFi menüsü NetworkManager ister

**Çözüm:** `/etc/netplan/99-network-manager.yaml` netplan renderer'ını `NetworkManager` yapar. `systemd-networkd-wait-online.service` devre dışı bırakılır. Yeniden başlatınca devreye girer.

### 9. Giriş, sudo ve açılış

- `/etc/sudoers.d/90-<kullanıcı>-nopasswd`, kurulmadan önce `visudo` ile denetlenir.
- `/etc/lightdm/lightdm.conf` dosyasına otomatik giriş, oturum ve uygun karşılama ekranı yazılır; varsayılan hedef `graphical.target` olur.
- Sonda initramfs güncellenir.

## Bilinen sınırlamalar

- **Donanımsal video çözme yok.** Debian'ın ffmpeg'i ve Chromium'u H618 video çözücüsünü (cedrus) desteklemez. Video CPU ile çözülür, GPU yalnızca görüntüler.
- **Güvenilir Vulkan hızlandırması yok.** PanVK bu GPU'yu resmi olarak desteklemez ve script onu etkinleştirmez.
- Yalnızca arm64 üzerindeki Debian trixie kabul edilir; başka sistemde script durur. Bu kartın WiFi çipi ve ekran donanımı için yazılmıştır.
- Anahtar paketinin adresinde sürüm numarası vardır. Raspberry Pi o sürümü kaldırırsa indirme başarısız olur ve scriptteki `KEY_DEB` / `KEY_SHA256` güncellenmelidir.

## Sorun giderme

| Belirti | Ne kontrol edilmeli |
|---|---|
| Siyah ekran veya oturum döngüsü | SSH ile X11'e geçin: `sudo SESSION=rpd-x bash scripts/setup.sh`, sonra yeniden başlatın. Günlükler: `journalctl -b -u lightdm`, `~/.xsession-errors` |
| Çizim yavaş | `eglinfo -B -p gbm`, `es2_info` veya `glxinfo -B` çıktısı `Mali-G31 (Panfrost)` göstermeli |
| `eglinfo`'da `llvmpipe` görünüyor | Normaldir: yazılımsal "Device platform" girdisidir. GBM platformuna bakın |
| WiFi yok | `lsmod \| grep rtw88`, `rfkill list`, `sudo dmesg \| grep rtw`, `nmtui` |

## Değiştirilen dosyalar

| Yol | Değişiklik |
|---|---|
| `/etc/apt/sources.list.d/raspi.sources` | RPi deposu |
| `/etc/apt/preferences.d/raspi-pin` | Pin kuralları |
| `/etc/apt/sources.list.d/debian.sources` | Güvenlik deposu adresi |
| `/etc/modprobe.d/8821cu.conf` | Kara liste satırı yorumlanır |
| `/etc/modprobe.d/zz-bpi-wifi.conf` | rfkill ve ülke kodu |
| `/etc/modules-load.d/panfrost.conf` | Panfrost açılışta yüklenir |
| `/etc/xdg/labwc*/environment` | GLES2 çizicisi |
| `/etc/X11/xorg.conf.d/20-sun4i-panfrost.conf` | Xorg GPU ayarı |
| `/etc/chromium.d/99-panfrost` | Chromium bayrakları |
| `/etc/mpv/mpv.conf` | Video çıkışı |
| `/etc/netplan/99-network-manager.yaml` | Renderer |
| `/etc/sudoers.d/90-<kullanıcı>-nopasswd` | Şifresiz sudo |
| `/etc/lightdm/lightdm.conf`, `/etc/X11/default-display-manager` | Otomatik giriş |

## Depo yapısı

```
scripts/setup.sh   kurulum scripti
SKILL.md           Claude Code skill biçiminde notlar
README.md          İngilizce anlatım
README.tr.md       bu dosya
LICENSE            MIT lisansı
```

## Kaynaklar

- [raspberrypi-ui](https://github.com/raspberrypi-ui): RPi masaüstü bileşenlerinin kaynağı
- [rpios-look](https://github.com/b1ack0p/rpios-look): paketleri yeniden paketleyen, amd64 için benzer bir proje; arm64'te RPi deposu doğrudan kullanılabiliyor

## Lisans

[MIT](LICENSE). Yalnızca bu script ve belgeleri kapsar; scriptin kurduğu yazılımlar kendi lisanslarına tabidir.
