# ZN-M2 OpenWrt Vanilla Builder

Build otomatis firmware **polosan** (seperti OpenWrt official + LuCI Bootstrap) untuk **ZN-M2** varian **RAM 256 MB**, **tanpa WiFi**, **tanpa USB**, dan **tanpa NSS offload/firmware** agar RAM tetap lega, lengkap dengan repo **GitHub Pages** berisi seluruh `kmod-*` (`CONFIG_ALL_KMODS=y`) dari kernel yang sama sehingga kompatibel 100%.

## Dua Varian Build

| Varian | Source | Kernel | Package Manager | Workflow | Feed `core` / `kmods` (GitHub Pages) |
|---|---|---|---|---|---|
| **V1 (Ringan)** | `openwrt-fork/sdf8057-ipq6000` (`19.07-SNAPSHOT`) | `4.4.60` | `opkg` | `build-v1-4.4.yml` | `/v1-4.4/targets/ipq60xx/generic/packages` |
| **V2 (Modern)** | `LiBwrt/openwrt-6.x` (`25.12-nss`) | `6.12` | `apk` | `build-v2-6.12.yml` | `/v2-6.12/targets/qualcommax/ipq60xx/packages/packages.adb` |

## Setelan Bawaan (Persis OpenWrt Official)
- **IP LAN:** `192.168.1.1`
- **Password root:** kosong (atur saat pertama login)
- **LuCI:** English, tema Bootstrap
- **NTP:** `0.openwrt.pool.ntp.org`, `1.openwrt.pool.ntp.org`, `id.pool.ntp.org`, `time.cloudflare.com`
- **Mapping port Ethernet:**
  - **V1 (`4.4.60`):** `eth0` = WAN, `eth1 eth2 eth3` = `br-lan`
  - **V2 (`6.12`):** `wan` (`dp5`) = WAN, `lan1` (`dp4`) / `lan2` (`dp2`) / `lan3` (`dp1`) = `br-lan`

## Optimasi RAM (256 MB)
- **V1:** menghapus `nss-firmware-ipq6018`, `kmod-qca-nss-drv*`, `kmod-qca-nss-ecm`, `kmod-qca-nss-crypto`, `kmod-usb*`, `autocore-arm`, `luci-app-cpufreq`, dan seluruh paket ekstra (hanya mempertahankan `kmod-qca-nss-dp` + `kmod-qca-ssdk` untuk port Ethernet).
- **V2:** menghapus WiFi (`ath11k`), USB, NSS drv/ecm/crypto/ifb, storage/fs tools, serta menambahkan DTS khusus `ipq6000-zn-m2.dtsi` + patch `ipq6000-m2.dts`:
  - menonaktifkan `q6_region` (menghemat **~55 MB RAM**), `q6v5_wcss`, `wifi`, `usb2`, `usb3`, `qusb_phy_0/1`, `ssphy_0`, `pcie_phy`;
  - menghapus `#include "ipq6018-nss.dtsi"` (mempertahankan `nss_region` `0x40000000` 16 MB reserved sesuai patch stabilitas IPQ6018);
  - mempertahankan `edma`, `nss-dp`, `switch`, `mdio`, `qpic_nand`, dan partisi `smem-part`.

## Feed Paket (`opkg` / `apk`)
- **V1 (`opkg`):**
  - `openwrt_core` → GitHub Pages repo ini (`/v1-4.4/...`) — signed dengan build key sendiri
  - `openwrt_base`, `openwrt_packages`, `openwrt_routing`, `openwrt_telephony` → `downloads.openwrt.org/releases/19.07.10`
  - `openwrt_luci` → `downloads.immortalwrt.org/releases/packages-18.06/.../luci` (menghindari bentrok `luci-compat` dengan `luci-base`)
- **V2 (`apk`):**
  - `core` / `kmods` → GitHub Pages repo ini (`/v2-6.12/.../packages.adb`) — signed dengan build key sendiri
  - `base`, `luci`, `packages`, `routing`, `telephony` → `downloads.immortalwrt.org/releases/25.12-SNAPSHOT`

## Peringatan Flashing
> **PENTING untuk V2 (Kernel `6.12`):**
> Karena ini lompatan besar dari kernel `4.4` → `6.12` disertai perubahan DTS `reserved-memory`, **flash bersih (tanpa *keep settings*)** dan pastikan **akses U-Boot recovery siap** sebelum melakukan flash pertama kali.

## Cara Menjalankan Build
Buka tab **Actions** di GitHub → pilih **Build V1 (Kernel 4.4 / opkg)** atau **Build V2 (Kernel 6.12 / apk)** → klik **Run workflow**.
- Artefak firmware (`*factory.ubi`, `*sysupgrade.bin`, `.manifest`, `sha256sums.txt`) muncul di tab **Releases**.
- Feed `core` / `kmods` otomatis diperbarui di branch **`gh-pages`** (GitHub Pages).
