#!/bin/bash
set -euo pipefail

GITHUB_PAGES_BASE="${GITHUB_PAGES_BASE:-https://downloadajalahya1.github.io/zn-m2-openwrt-vanilla}"

# 1. Install ported ZN-M2 DTS (headless, no WiFi/Q6, no USB, no NSS)
DTS_DEST="target/linux/qualcommax/files/arch/arm64/boot/dts/qcom/ipq6000-zn-m2.dts"
cp "$GITHUB_WORKSPACE/dts/ipq6000-zn-m2.dts" "$DTS_DEST"
echo "Installed $DTS_DEST"

python3 - <<'PY'
import pathlib, re

# 2. Strip WiFi, USB, and ext4/storage tools from qualcommax Makefile (keep only Ethernet + buttons/LEDs + uboot-envtools)
mk_path = pathlib.Path("target/linux/qualcommax/Makefile")
mk = mk_path.read_text()
pattern = r"DEFAULT_PACKAGES \+= \\(?:\n\t.*)+"
replacement = (
    "DEFAULT_PACKAGES += \\\n"
    "\tkmod-leds-gpio kmod-gpio-button-hotplug \\\n"
    "\tkmod-qca-nss-dp uboot-envtools"
)
new_mk, count = re.subn(pattern, replacement, mk, count=1)
assert count == 1, f"Failed to patch {mk_path}: matched {count}"
mk_path.write_text(new_mk)
print("Patched", mk_path)

# 3. Strip ath11k-firmware-ipq6018 from ipq60xx target.mk
tgt_path = pathlib.Path("target/linux/qualcommax/ipq60xx/target.mk")
tgt = tgt_path.read_text()
new_tgt, count = re.subn(r"^DEFAULT_PACKAGES \+=.*\n?", "", tgt, flags=re.M)
assert count == 1, f"Failed to patch {tgt_path}: matched {count}"
tgt_path.write_text(new_tgt)
print("Patched", tgt_path)

# 4. Register Device/zn_m2 in target/linux/qualcommax/image/ipq60xx.mk
img_path = pathlib.Path("target/linux/qualcommax/image/ipq60xx.mk")
img = img_path.read_text()
if "define Device/zn_m2" not in img:
    zn_def = """
define Device/zn_m2
	$(call Device/FitImage)
	$(call Device/UbiFit)
	DEVICE_VENDOR := ZN
	DEVICE_MODEL := M2
	DEVICE_DTS := ipq6000-zn-m2
	DEVICE_DTS_CONFIG := config@cp03-c1
	BLOCKSIZE := 128k
	PAGESIZE := 2048
	SOC := ipq6000
endef
TARGET_DEVICES += zn_m2
"""
    img_path.write_text(img.rstrip() + "\n" + zn_def)
    print("Added Device/zn_m2 to", img_path)

# 5. Add zn,m2 interface mapping in 02_network (dp5=wan, dp4=lan1, dp2=lan2, dp1=lan3)
net_path = pathlib.Path("target/linux/qualcommax/ipq60xx/base-files/etc/board.d/02_network")
net = net_path.read_text()
anchor = "\tqihoo,360v6)\n"
assert anchor in net, f"Anchor not found in {net_path}"
if "zn,m2)" not in net:
    net_path.write_text(net.replace(anchor, "\tqihoo,360v6|\\\n\tzn,m2)\n", 1))
    print("Added zn,m2 to", net_path)

# 6. Add zn,m2 sysupgrade handler in platform.sh (nand_do_upgrade)
plat_path = pathlib.Path("target/linux/qualcommax/ipq60xx/base-files/lib/upgrade/platform.sh")
plat = plat_path.read_text()
assert anchor in plat, f"Anchor not found in {plat_path}"
if "zn,m2)" not in plat:
    plat_path.write_text(plat.replace(anchor, "\tqihoo,360v6|\\\n\tzn,m2)\n", 1))
    print("Added zn,m2 to", plat_path)

# 7. Clean release description
rel_path = pathlib.Path("package/base-files/files/etc/openwrt_release")
rel = rel_path.read_text()
rel = re.sub(r"DISTRIB_DESCRIPTION=.*", "DISTRIB_DESCRIPTION='OpenWrt 25.12 ZN-M2 Vanilla'", rel)
rel_path.write_text(rel)
print("Patched", rel_path)

# 8. Run kernel olddefconfig during Kernel/Configure/Default so CONFIG_ALL_KMODS=y
#    never aborts syncconfig on unset (NEW) symbols, and hash .vermagic from final .config.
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

# Clear cached targetinfo so make defconfig sees zn_m2 and stripped DEFAULT_PACKAGES
rm -rf tmp/

# 9. First-boot uci-defaults: self-hosted APK core/kmods feed + official OpenWrt 25.12-SNAPSHOT user-space feeds + NTP
mkdir -p files/etc/uci-defaults
cat <<EOF > files/etc/uci-defaults/99-zn-m2-vanilla
#!/bin/sh

mkdir -p /etc/apk/repositories.d
cat <<'FEEDS' > /etc/apk/repositories.d/distfeeds.list
${GITHUB_PAGES_BASE}/v3-official-25.12/targets/qualcommax/ipq60xx/packages/packages.adb
https://downloads.openwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/base/packages.adb
https://downloads.openwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/luci/packages.adb
https://downloads.openwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/packages/packages.adb
https://downloads.openwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/routing/packages.adb
https://downloads.openwrt.org/releases/25.12-SNAPSHOT/packages/aarch64_cortex-a53/telephony/packages.adb
FEEDS

if uci -q get luci.main >/dev/null 2>&1; then
	uci set luci.main.lang='en'
	uci set luci.main.mediaurlbase='/luci-static/bootstrap'
	uci commit luci
fi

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

echo "V3 diy-part2 complete."
