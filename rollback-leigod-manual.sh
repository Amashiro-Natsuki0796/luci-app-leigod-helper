#!/bin/sh
# 回滚“手动加速设备”页面和后台同步服务。
# 不会修改原版雷神插件、DHCP、网络或防火墙配置。

set -u

if opkg status luci-app-leigod-helper >/dev/null 2>&1; then
	opkg remove luci-app-leigod-helper
fi

/etc/init.d/leigod-manual-sync stop 2>/dev/null || true
/etc/init.d/leigod-manual-sync disable 2>/dev/null || true

rm -f \
	/etc/config/leigod_manual \
	/etc/init.d/leigod-manual-sync \
	/usr/local/sbin/leigod-manual-sync \
	/usr/lib/lua/luci/controller/leigod_manual.lua \
	/usr/lib/lua/luci/model/cbi/leigod/manual.lua \
	/usr/lib/lua/luci/view/leigod/manual.htm \
	/tmp/run/leigod-manual-owned \
	/tmp/run/leigod-manual-desired \
	/tmp/leigod_manual_sync.log \
	/tmp/luci-app-leigod-helper_1.0.0-8_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-7_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-6_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-5_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-4_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-3_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-2_all.ipk \
	/tmp/luci-app-leigod-helper_1.0.0-1_all.ipk

rm -rf /tmp/luci-modulecache
rm -f /tmp/luci-indexcache /tmp/luci-indexcache.*

/etc/init.d/uhttpd restart

echo "已回滚手动加速设备页面和同步服务。"
echo "原始插件未改动；当前 target_PC 集合内容保持不变，可用 ipset list target_PC 查看。"
