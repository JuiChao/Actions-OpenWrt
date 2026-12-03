#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#

# Modify default IP
sed -i 's/192.168.1.1/192.168.123.1/g' package/base-files/files/bin/config_generate

# Delete somefeeds
# rm -rf ./openwrt/feeds/luci/applications/luci-app-passwall 
# rm -rf ./openwrt/feeds/luci/applications/luci-app-passwall2

# 修改 package/kernel/mt76/Makefile 启用 360T7 MTK 无线硬件加速
if ! grep -q "wed_enable=Y" package/kernel/mt76/Makefile; then
    sed -i '/AutoProbe,mt7915e/a\  ifdef CONFIG_TARGET_mediatek_filogic\n    MODPARAMS.mt7915e:=wed_enable=Y\n  endif' package/kernel/mt76/Makefile
fi

# 修正 PassWall uci-defaults 对 fw3 的误判（仅在未适配 fw4 时修补）
pw_defaults="feeds/passwall_luci/luci-app-passwall/root/etc/uci-defaults/luci-app-passwall"
if [ -f "$pw_defaults" ] && ! grep -q "/sbin/fw4" "$pw_defaults"; then
    sed -i 's/\[ -x "\/sbin\/fw3" \]/\[ -x "\/sbin\/fw3" \] \&\& \[ ! -x "\/sbin\/fw4" \]/g' "$pw_defaults"
fi

# 修复 luci-app-upnp 无法解析带有 counter 计数器的 nftables UPnP 规则导致网页显示空白的 Bug（具备严格幂等性与安全性）
for upnp_file in feeds/luci/applications/luci-app-upnp/root/usr/share/rpcd/ucode/luci.upnp package/feeds/luci/luci-app-upnp/root/usr/share/rpcd/ucode/luci.upnp; do
    if [ -f "$upnp_file" ] && ! grep -F -q '.*dnat ip to' "$upnp_file"; then
        sed -i --follow-symlinks 's/th dport (\[0-9\]+) dnat ip to/th dport ([0-9]+) .*dnat ip to/' "$upnp_file"
    fi
done

# 修复 Argon 主题下「状态-信道分析」5GHz 标签页因 display:none 导致画布宽度为 0 及 160MHz 信号 NaN 消失的 Bug（具备严格幂等性与安全性）
for argon_css in feeds/luci/themes/luci-theme-argon/htdocs/luci-static/argon/css/cascade.css package/feeds/luci/luci-theme-argon/htdocs/luci-static/argon/css/cascade.css; do
    if [ -f "$argon_css" ] && ! grep -F -q 'admin-status-channel_analysis' "$argon_css"; then
        cat << 'EOF' >> "$argon_css"

/* Fix Channel Analysis hidden tab (5GHz) zero-width SVG calculation */
[data-page="admin-status-channel_analysis"] [data-tab-title]:not([data-tab-active="true"]) {
  display: block !important;
  height: 0 !important;
  padding: 0 !important;
  overflow: hidden !important;
  box-shadow: none !important;
}
EOF
    fi
done

for ca_js in feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/channel_analysis.js package/feeds/luci/luci-mod-status/htdocs/luci-static/resources/view/status/channel_analysis.js; do
    if [ -f "$ca_js" ] && ! grep -F -q 'if (chan_offset == null) return;' "$ca_js"; then
        sed -i --follow-symlinks 's/const chan_offset = offset_tbl\[channel\];/const chan_offset = offset_tbl[channel]; if (chan_offset == null) return;/' "$ca_js"
    fi
done

# Modify default theme
#sed -i 's/luci-theme-bootstrap/luci-theme-material/g' feeds/luci/collections/luci/Makefile

# Modify KERNEL version
#sed -i 's/KERNEL_PATCHVER:=6.12/KERNEL_PATCHVER:=6.18/g' target/linux/mediatek/Makefile

# 补全 tools/elfutils 对 tools/bison 的编译依赖，修复多核并行编译抢跑报错（具备严格幂等性）
if [ -f tools/Makefile ] && ! grep -q "elfutils/compile.*bison/compile" tools/Makefile; then
    sed -i '/elfutils\/compile :=/s#:= #:= $(curdir)/bison/compile #' tools/Makefile
fi

# 激活 Ccache 编译缓存以加速后续二次编译（具备严格幂等性与安全性）
if [ -f .config ]; then
    sed -i '/CONFIG_DEVEL=/d; /CONFIG_DEVEL is not set/d' .config
    sed -i '/CONFIG_CCACHE=/d; /CONFIG_CCACHE is not set/d' .config
    echo "CONFIG_DEVEL=y" >> .config
    echo "CONFIG_CCACHE=y" >> .config
    # 限制 Ccache 缓存上限为 5GB，适配 GitHub Actions 10GB 配额
    mkdir -p .ccache
    [ -f .ccache/ccache.conf ] || echo "max_size = 5.0G" > .ccache/ccache.conf
    # 确保 staging_dir/host/bin/ccache 可执行，防止复用 Toolchain 缓存时缺少 ccache 导致 CMake 包编译失败
    mkdir -p staging_dir/host/bin
    if [ ! -x staging_dir/host/bin/ccache ] && [ -x /usr/bin/ccache ]; then
        ln -sf /usr/bin/ccache staging_dir/host/bin/ccache
    fi
    # 固化 Go 编译缓存路径以加速 PassWall 生态组件编译（具备幂等性）
    sed -i '/CONFIG_GOLANG_BUILD_CACHE_DIR=/d' .config
    echo 'CONFIG_GOLANG_BUILD_CACHE_DIR="/workdir/openwrt/.gocache"' >> .config
    mkdir -p .gocache
fi
