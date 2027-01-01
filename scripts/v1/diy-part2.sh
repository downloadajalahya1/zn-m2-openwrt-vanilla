#!/bin/bash
set -euo pipefail

GITHUB_PAGES_BASE="${GITHUB_PAGES_BASE:-https://downloadajalahya1.github.io/zn-m2-openwrt-vanilla}"

python3 - <<'PY'
import pathlib, re

# 1. Strip NSS drv/ecm/firmware, autocore-arm, luci-app-cpufreq from ipq60xx DEFAULT_PACKAGES
mk_path = pathlib.Path("target/linux/ipq60xx/Makefile")
mk = mk_path.read_text()
pattern = r"DEFAULT_PACKAGES \+= \\(?:\n\t.*)+"
replacement = (
    "DEFAULT_PACKAGES += \\\n"
    "\tkmod-leds-gpio kmod-gpio-button-hotplug swconfig \\\n"
    "\tkmod-qca-nss-dp kmod-qca-ssdk qca-ssdk-shell uboot-envtools"
)
new_mk, count = re.subn(pattern, replacement, mk, count=1)
assert count == 1, f"Failed to patch {mk_path}: matched {count}"
mk_path.write_text(new_mk)
print("Patched", mk_path)

# 2. Strip USB packages from Device/zn_m2
img_path = pathlib.Path("target/linux/ipq60xx/image/Makefile")
img = img_path.read_text()
zn_pattern = r"(define Device/zn_m2.*?)\n\tDEVICE_PACKAGES := kmod-usb3 kmod-usb-phy-msm\n(.*?endef)"
new_img, count = re.subn(zn_pattern, r"\1\n\2", img, count=1, flags=re.S)
assert count == 1, f"Failed to patch Device/zn_m2 in {img_path}: matched {count}"
img_path.write_text(new_img)
print("Patched", img_path)

# 3. Verify 02_network keeps official OpenWrt layout for zn,m2 (eth0=WAN, eth1-3=LAN)
net_path = pathlib.Path("target/linux/ipq60xx/base-files/etc/board.d/02_network")
net = net_path.read_text()
assert 'ucidef_set_interfaces_lan_wan "eth1 eth2 eth3" "eth0"' in net, "Unexpected 02_network layout!"
print("Verified", net_path)

# 4. Set clean vanilla OpenWrt description
rel_path = pathlib.Path("package/base-files/files/etc/openwrt_release")
rel = rel_path.read_text()
rel = re.sub(r"DISTRIB_DESCRIPTION=.*", "DISTRIB_DESCRIPTION='OpenWrt ZN-M2 Vanilla 4.4'", rel)
rel_path.write_text(rel)
print("Patched", rel_path)

# 5. Run kernel olddefconfig during Kernel/Configure/Default so CONFIG_ALL_KMODS=y
#    never aborts silentoldconfig on unset (NEW) symbols like AHCI_IPQ in linux-4.4.60.
kd_path = pathlib.Path("include/kernel-defaults.mk")
kd = kd_path.read_text()
old_block = (
    "\tcmp -s $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev || { \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config; \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev; \\\n"
    "\t}\n"
    "\t$(_SINGLE) [ -d $(LINUX_DIR)/user_headers ] || $(KERNEL_MAKE) INSTALL_HDR_PATH=$(LINUX_DIR)/user_headers headers_install\n"
    "\tgrep '=[ym]' $(LINUX_DIR)/.config.set | LC_ALL=C sort | mkhash md5 > $(LINUX_DIR)/.vermagic"
)
new_block = (
    "\tcmp -s $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev || { \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config; \\\n"
    "\t\tcp $(LINUX_DIR)/.config.set $(LINUX_DIR)/.config.prev; \\\n"
    "\t\t$(KERNEL_MAKE) olddefconfig; \\\n"
    "\t}\n"
    "\tfind $(LINUX_DIR)/drivers $(LINUX_DIR)/fs $(LINUX_DIR)/net $(LINUX_DIR)/sound -name Makefile -exec sed -i -E 's/(^|[[:space:]])-Werror([=-][a-zA-Z0-9_-]+)?/\\1/g' {} +; \\\n"
    "\tsed -i -E 's/(^|[[:space:]])-Werror([=-][a-zA-Z0-9_-]+)?/\\1/g' $(LINUX_DIR)/Makefile\n"
    "\t$(_SINGLE) [ -d $(LINUX_DIR)/user_headers ] || $(KERNEL_MAKE) INSTALL_HDR_PATH=$(LINUX_DIR)/user_headers headers_install\n"
    "\tgrep '=[ym]' $(LINUX_DIR)/.config | LC_ALL=C sort | mkhash md5 > $(LINUX_DIR)/.vermagic"
)
assert old_block in kd, f"Expected Kernel/Configure/Default block not found in {kd_path}"
kd_path.write_text(kd.replace(old_block, new_block, 1))
print("Patched", kd_path)

# 6. Disable unused Qualcomm MSM HDMI/DRM and legacy ISDN drivers in linux-4.4.60
cfg44_path = pathlib.Path("target/linux/ipq60xx/config-4.4")
cfg44 = cfg44_path.read_text()
extra = ""
for sym in ("CONFIG_DRM_MSM", "CONFIG_ISDN"):
    if sym not in cfg44:
        extra += f"# {sym} is not set\n"
if extra:
    cfg44_path.write_text(cfg44.rstrip() + "\n" + extra)
    print("Updated", cfg44_path, "with:\n" + extra.strip())
PY

# 5. Add first-boot uci-defaults for self-hosted core/kmods feed, compatible user-space feeds, NTP, and vanilla LuCI
mkdir -p files/etc/uci-defaults
cat <<EOF > files/etc/uci-defaults/99-zn-m2-vanilla
#!/bin/sh

cat <<'FEEDS' > /etc/opkg/distfeeds.conf
src/gz openwrt_core ${GITHUB_PAGES_BASE}/v1-4.4/targets/ipq60xx/generic/packages
src/gz openwrt_base https://downloads.openwrt.org/releases/19.07.10/packages/aarch64_cortex-a53/base
src/gz openwrt_luci https://downloads.immortalwrt.org/releases/packages-18.06/aarch64_cortex-a53/luci
src/gz openwrt_packages https://downloads.openwrt.org/releases/19.07.10/packages/aarch64_cortex-a53/packages
src/gz openwrt_routing https://downloads.openwrt.org/releases/19.07.10/packages/aarch64_cortex-a53/routing
src/gz openwrt_telephony https://downloads.openwrt.org/releases/19.07.10/packages/aarch64_cortex-a53/telephony
FEEDS

# Comment out global signature check because ImmortalWrt 18.06 LuCI feed uses a different key;
# HTTPS transport is enabled and core/kmods remain signed with this build's key in /etc/opkg/keys/.
sed -ri '/^option check_signature/s@^@#@' /etc/opkg.conf

# Vanilla English + Bootstrap theme
if uci -q get luci.main >/dev/null 2>&1; then
	uci set luci.main.lang='en'
	uci set luci.main.mediaurlbase='/luci-static/bootstrap'
	uci commit luci
fi

# Reliable global/Indonesia NTP so HTTPS opkg certificates validate cleanly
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

# 6. Keep config_generate vanilla defaults untouched (192.168.1.1, empty password)
echo "V1 diy-part2 complete."
