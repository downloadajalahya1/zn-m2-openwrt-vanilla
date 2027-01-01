#!/bin/bash
set -euo pipefail

GITHUB_PAGES_BASE="${GITHUB_PAGES_BASE:-https://downloadajalahya1.github.io/zn-m2-openwrt-vanilla}"

python3 - <<'PY'
import pathlib, re

# 1. Strip WiFi, USB, NSS drv/ecm/crypto/ifb, storage, and extras from qualcommax Makefile
mk_path = pathlib.Path("target/linux/qualcommax/Makefile")
mk = mk_path.read_text()
pattern = r"DEFAULT_PACKAGES \+= \\(?:\n\t.*)+"
replacement = (
    "DEFAULT_PACKAGES += \\\n"
    "\tluci uboot-envtools \\\n"
    "\tkmod-gpio-button-hotplug kmod-leds-gpio \\\n"
    "\tkmod-phy-qca83xx kmod-qca-nss-dp"
)
new_mk, count = re.subn(pattern, replacement, mk, count=1)
assert count == 1, f"Failed to patch {mk_path}: matched {count}"
mk_path.write_text(new_mk)
print("Patched", mk_path)

# 2. Strip ath11k-firmware-ipq6018, nss-firmware-ipq60xx, kmod-qca-nss-crypto from ipq60xx target.mk
tgt_path = pathlib.Path("target/linux/qualcommax/ipq60xx/target.mk")
tgt = tgt_path.read_text()
new_tgt, count = re.subn(r"^DEFAULT_PACKAGES \+=.*\n?", "", tgt, flags=re.M)
assert count == 1, f"Failed to patch {tgt_path}: matched {count}"
tgt_path.write_text(new_tgt)
print("Patched", tgt_path)

# 3. Strip ipq-wifi-zn_m2 from Device/zn_m2 in image/ipq60xx.mk
img_path = pathlib.Path("target/linux/qualcommax/image/ipq60xx.mk")
img = img_path.read_text()
zn_pattern = r"(define Device/zn_m2.*?)\n\tDEVICE_PACKAGES := ipq-wifi-zn_m2\n(.*?endef)"
new_img, count = re.subn(zn_pattern, r"\1\n\2", img, count=1, flags=re.S)
assert count == 1, f"Failed to patch Device/zn_m2 in {img_path}: matched {count}"
img_path.write_text(new_img)
print("Patched", img_path)

# 4. Create zn-m2-specific dtsi without ipq6018-nss.dtsi (keeps nss_region reserved per patch 0135 for stability,
#    keeps dp1/dp2/dp4/dp5, edma, switch, mdio, qpic_nand, smem_region, bootloader, sbl, tz intact)
dts_dir = pathlib.Path("target/linux/qualcommax/files/arch/arm64/boot/dts/qcom")
cmiot_dtsi = (dts_dir / "ipq6000-cmiot.dtsi").read_text()
include_line = '#include "ipq6018-nss.dtsi"\n'
assert include_line in cmiot_dtsi, "Expected ipq6018-nss.dtsi include in ipq6000-cmiot.dtsi"
zn_dtsi = cmiot_dtsi.replace(include_line, "")
(dts_dir / "ipq6000-zn-m2.dtsi").write_text(zn_dtsi)
print("Created", dts_dir / "ipq6000-zn-m2.dtsi")

# 5. Patch ipq6000-m2.dts to disable Q6 (reclaims 55 MB RAM), WiFi, USB2/USB3, PHYs, and PCIe PHY
m2_dts_path = dts_dir / "ipq6000-m2.dts"
m2_dts = m2_dts_path.read_text()
assert '#include "ipq6000-cmiot.dtsi"' in m2_dts, "Expected ipq6000-cmiot.dtsi include in ipq6000-m2.dts"
m2_dts = m2_dts.replace('#include "ipq6000-cmiot.dtsi"', '#include "ipq6000-zn-m2.dtsi"')

wifi_block_pattern = r"&wifi \{.*?\};\n?"
disable_block = """&q6_region {
	status = "disabled";
};

&q6v5_wcss {
	status = "disabled";
};

&wifi {
	status = "disabled";
};

&usb2 {
	status = "disabled";
};

&usb3 {
	status = "disabled";
};

&qusb_phy_0 {
	status = "disabled";
};

&qusb_phy_1 {
	status = "disabled";
};

&ssphy_0 {
	status = "disabled";
};

&pcie_phy {
	status = "disabled";
};
"""
new_m2_dts, count = re.subn(wifi_block_pattern, disable_block, m2_dts, count=1, flags=re.S)
assert count == 1, f"Failed to patch &wifi block in {m2_dts_path}: matched {count}"
m2_dts_path.write_text(new_m2_dts)
print("Patched", m2_dts_path)

# 6. Verify 02_network sets vanilla WAN + LAN for zn,m2 (dp5=wan, dp4=lan1, dp2=lan2, dp1=lan3)
net_path = pathlib.Path("target/linux/qualcommax/ipq60xx/base-files/etc/board.d/02_network")
net = net_path.read_text()
assert 'ucidef_set_interfaces_lan_wan "lan1 lan2 lan3" "wan"' in net, "Unexpected 02_network layout!"
print("Verified", net_path)

# 7. Set clean vanilla OpenWrt description
rel_path = pathlib.Path("package/base-files/files/etc/openwrt_release")
rel = rel_path.read_text()
rel = re.sub(r"DISTRIB_DESCRIPTION=.*", "DISTRIB_DESCRIPTION='OpenWrt ZN-M2 Vanilla 6.12'", rel)
rel_path.write_text(rel)
print("Patched", rel_path)

# 8. Strip default-settings-chn and block-mount from include/target.mk DEFAULT_PACKAGES.tweak
tmk_path = pathlib.Path("include/target.mk")
tmk = tmk_path.read_text()
tmk_new = re.sub(
    r"DEFAULT_PACKAGES\.tweak:=\\(?:\n\t.*)+",
    "DEFAULT_PACKAGES.tweak:=\\\n\tluciconf_placeholder",
    tmk,
)
if tmk_new != tmk:
    tmk_new = tmk_new.replace("luciconf_placeholder", "luci")
    tmk_path.write_text(tmk_new)
    print("Patched", tmk_path)

# 9. Run kernel olddefconfig during Kernel/Configure/Default so CONFIG_ALL_KMODS=y and
#    uninstalled qca-nss-ecm never abort syncconfig on (NEW) symbols (e.g. NF_CONNTRACK_DSCPREMARK_EXT).
kd_path = pathlib.Path("include/kernel-defaults.mk")
kd = kd_path.read_text()
old_block = (
    "\tcmp -s $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev || { \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config; \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev; \\\n"
    "\t}\n"
    "\t$(_SINGLE) [ -d $(LINUX_DIR)/user_headers ] || $(KERNEL_MAKE) $(if $(findstring uml,$(BOARD)),ARCH=$(ARCH)) INSTALL_HDR_PATH=$(LINUX_DIR)/user_headers headers_install\n"
    "\tgrep '=[ym]' $(LINUX_DIR)/.config.set | LC_ALL=C sort | $(MKHASH) md5 > $(LINUX_DIR)/.vermagic"
)
new_block = (
    "\tcmp -s $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev || { \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config; \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev; \\\n"
    "\t\t$(KERNEL_MAKE) olddefconfig; \\\n"
    "\t}\n"
    "\t$(_SINGLE) [ -d $(LINUX_DIR)/user_headers ] || $(KERNEL_MAKE) $(if $(findstring uml,$(BOARD)),ARCH=$(ARCH)) INSTALL_HDR_PATH=$(LINUX_DIR)/user_headers headers_install\n"
    "\tgrep '=[ym]' $(LINUX_DIR)/.config | LC_ALL=C sort | $(MKHASH) md5 > $(LINUX_DIR)/.vermagic"
)
assert old_block in kd, f"Expected Kernel/Configure/Default block not found in {kd_path}"
kd_path.write_text(kd.replace(old_block, new_block, 1))
print("Patched", kd_path)
PY

# Print any reference to qca-nss-ecm for transparency, then uninstall it so Kconfig cannot force it into the no-NSS image
echo "=== References to qca-nss-ecm before uninstall ==="
grep -rn 'kmod-qca-nss-ecm' package/ target/ include/ config/ scripts/ feeds/nss_packages/ 2>/dev/null | head -n 40 || true
./scripts/feeds uninstall qca-nss-ecm || true

# Clear cached targetinfo so make defconfig re-reads our patched Makefiles/target.mk
rm -rf tmp/

# 8. Add first-boot uci-defaults for self-hosted APK core/kmods feed, ImmortalWrt 25.12 user-space feeds, NTP, and vanilla LuCI
mkdir -p files/etc/uci-defaults
cat <<EOF > files/etc/uci-defaults/99-zn-m2-vanilla
#!/bin/sh

mkdir -p /etc/apk/repositories.d
cat <<'FEEDS' > /etc/apk/repositories.d/distfeeds.list
${GITHUB_PAGES_BASE}/v2-6.12/targets/qualcommax/ipq60xx/packages/packages.adb
https://downloads.immortalwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/base/packages.adb
https://downloads.immortalwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/luci/packages.adb
https://downloads.immortalwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/packages/packages.adb
https://downloads.immortalwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/routing/packages.adb
https://downloads.immortalwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/telephony/packages.adb
FEEDS

# Vanilla English + Bootstrap theme
if uci -q get luci.main >/dev/null 2>&1; then
	uci set luci.main.lang='en'
	uci set luci.main.mediaurlbase='/luci-static/bootstrap'
	uci commit luci
fi

# Reliable global/Indonesia NTP so HTTPS apk certificates validate cleanly
uci -q delete system.ntp.server
uci add_list system.ntp.server='0.openwrt.pool.ntp.org'
uci add_list system.ntp.server='1.openwrt.pool.ntp.org'
uci add_list system.ntp.server='id.pool.ntp.org'
uci add_list system.ntp.server='time.cloudflare.com'
uci set system.ntp.enabled='1'
uci commit system

exit 0
EOF
chmod +x files/etc/uci-defaults/99-zn-m2-vanilla

echo "V2 diy-part2 complete."
