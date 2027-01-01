#!/bin/bash
set -euo pipefail

# Replace dead lazyoop feed mirrors with maintained openwrt-fork mirrors
cat <<'EOF' > feeds.conf.default
src-git packages https://github.com/openwrt-fork/sdf8057-packages.git;2023
src-git luci https://github.com/openwrt-fork/sdf8057-luci.git;2023
src-git routing https://github.com/openwrt/routing.git;openwrt-21.02
src-git telephony https://github.com/openwrt/telephony.git;openwrt-21.02
EOF

cat feeds.conf.default
