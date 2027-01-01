# ZN-M2 OpenWrt Vanilla Builder

Build otomatis firmware **polosan** (seperti OpenWrt official + LuCI Bootstrap) untuk **ZN-M2** varian **RAM 256 MB**, **tanpa WiFi**, **tanpa USB**, dan **tanpa NSS offload/firmware** agar RAM tetap lega, lengkap dengan repo **GitHub Pages** berisi seluruh `kmod-*` (`CONFIG_ALL_KMODS=y`) dari kernel yang sama sehingga kompatibel 100%.

## Empat Varian Build

| Varian | Source | Kernel | Package Manager | Workflow | Feed `core` / `kmods` |
|---|---|---|---|---|---|
| **V1 (Ringan)** | `openwrt-fork/sdf8057-ipq6000` (`19.07-SNAPSHOT`) | `4.4.60` | `opkg` | `build-v1-4.4.yml` | GitHub Pages `/v1-4.4/targets/ipq60xx/generic/packages` |
| **V2 (Modern / LiBwrt)** | `LiBwrt/openwrt-6.x` (`25.12-nss`) | `6.12` | `apk` | `build-v2-6.12.yml` | GitHub Pages `/v2-6.12/targets/qualcommax/ipq60xx/packages/packages.adb` |
| **V3 (Official OpenWrt)** | `openwrt/openwrt` (`openwrt-25.12` + port DTS `zn_m2`) | `6.12` | `apk` | `build-v3-official-25.12.yml` | GitHub Pages `/v3-official-25.12/targets/qualcommax/ipq60xx/packages/packages.adb` |
| **V3 Official Fast** | `openwrt/openwrt` tag `v25.12.7` + prebuilt toolchain/LLVM + `config.buildinfo` | `6.12` | `apk` | `build-v3-official-fast.yml` | Resmi `downloads.openwrt.org/releases/25.12.7` (verifikasi `vermagic` otomatis) |

## Setelan Bawaan (Persis OpenWrt Official)
- **IP LAN:** `192.168.1.1`
- **Password root:** kosong (atur saat pertama login)
- **LuCI:** English, tema Bootstrap
- **NTP:** `0.openwrt.pool.ntp.org`, `1.openwrt.pool.ntp.org`, `id.pool.ntp.org`, `time.cloudflare.com`
- **Mapping port Ethernet:**
  - **V1 (`4.4.60`):** `eth0` = WAN, `eth1 eth2 eth3` = `br-lan`
  - **V2 & V3 (`6.12`):** `wan` (`dp5`) = WAN, `lan1` (`dp4`) / `lan2` (`dp2`) / `lan3` (`dp1`) = `br-lan`

## Optimasi RAM (256 MB)
- **V1:** menghapus `nss-firmware-ipq6018`, `kmod-qca-nss-drv*`, `kmod-qca-nss-ecm`, `kmod-qca-nss-crypto`, `kmod-usb*`, `autocore-arm`, `luci-app-cpufreq`, dan seluruh paket ekstra (hanya mempertahankan `kmod-qca-nss-dp` + `kmod-qca-ssdk` untuk port Ethernet).
- **V2:** menghapus WiFi (`ath11k`), USB, NSS drv/ecm/crypto/ifb, storage/fs tools, `default-settings-chn`, mengaktifkan `CONFIG_IPQ_MEM_PROFILE_256=y`, serta menambahkan DTS khusus `ipq6000-zn-m2.dtsi` + patch `ipq6000-m2.dts`.
- **V3:** berbasis `openwrt/openwrt` murni (tanpa patch NSS/feed pihak ketiga), mem-port `dts/ipq6000-zn-m2.dts` dengan `q6_region` (~55 MB), `q6v5_wcss`, `wifi`, `usb2`, `usb3`, `qusb_phy_0/1`, `ssphy_0`, dan `pcie_phy` dinonaktifkan (`nss_region` 16 MB tetap reserved sesuai patch stabilitas 0135), serta hanya menyertakan `kmod-leds-gpio`, `kmod-gpio-button-hotplug`, `kmod-qca-nss-dp` (+ `kmod-qca-ssdk`), `uboot-envtools`, dan LuCI.

## Feed Paket (`opkg` / `apk`)
- **V1 (`opkg`):**
  - `openwrt_core` → GitHub Pages repo ini (`/v1-4.4/...`) — signed dengan build key sendiri
  - `openwrt_base`, `openwrt_packages`, `openwrt_routing`, `openwrt_telephony` → `downloads.openwrt.org/releases/19.07.10`
  - `openwrt_luci` → `downloads.immortalwrt.org/releases/packages-18.06/.../luci` (menghindari bentrok `luci-compat` dengan `luci-base`)
- **V2 (`apk`):**
  - `core` / `kmods` → GitHub Pages repo ini (`/v2-6.12/.../packages.adb`) — signed dengan build key sendiri
  - `base`, `luci`, `packages`, `routing`, `telephony` → `downloads.immortalwrt.org/releases/25.12-SNAPSHOT`
- **V3 (`apk`):**
  - `core` / `kmods` → GitHub Pages repo ini (`/v3-official-25.12/.../packages.adb`) — signed dengan build key sendiri
  - `base`, `luci`, `packages`, `routing`, `telephony` → official `downloads.openwrt.org/releases/25.12-SNAPSHOT`

## Peringatan Flashing
> **PENTING untuk V2 & V3 (Kernel `6.12`):**
> Karena ini lompatan besar dari kernel `4.4` → `6.12` disertai perubahan DTS `reserved-memory` (dan DTS port baru pada V3), **flash bersih (tanpa *keep settings*)** dan pastikan **akses U-Boot recovery siap** sebelum melakukan flash pertama kali.

## Cara Menjalankan Build
Buka tab **Actions** di GitHub → pilih **Build V1**, **Build V2**, atau **Build V3 (Official OpenWrt 25.12 / apk)** → klik **Run workflow**.
- Artefak firmware (`*factory.ubi`, `*sysupgrade.bin`, `.manifest`, `sha256sums.txt`) muncul di tab **Releases**.
- Feed `core` / `kmods` otomatis diperbarui di branch **`gh-pages`** (GitHub Pages).
