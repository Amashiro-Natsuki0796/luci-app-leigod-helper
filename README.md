# 雷神辅助插件源码

本项目是安装在 OpenWrt 上的 LuCI 辅助工具，用于：

- 点击添加或移除需要加速的设备；
- 在雷神 PC 加速任务启动时自动维护 `target_PC`；
- 显示设备在线状态、局域网延迟、最近加速速率和连接；
- 显示雷神节点通道延迟、丢包率、代理端口和 TPROXY 累计流量；
- 提供“保存&应用”“保存”“复位”三个默认操作按钮。

## 目录

```text
src/
├── debian-binary
├── luci-app-leigod-helper/
│   ├── control/
│   │   ├── control
│   │   ├── postinst
│   │   ├── prerm
│   │   └── postrm
│   ├── payload/
│   │   ├── etc/init.d/leigod-manual-sync
│   │   ├── usr/lib/lua/luci/controller/leigod_manual.lua
│   │   ├── usr/lib/lua/luci/view/leigod/manual.htm
│   │   ├── usr/local/sbin/leigod-manual-sync
│   │   └── usr/share/leigod-helper/leigod_manual.default
│   └── run-header.sh
└── reference/
    └── official-plugin-installed-snapshot/
scripts/
└── build-ipk.sh
outputs/
├── luci-app-leigod-helper_1.0.0-1_all.ipk
├── luci-app-leigod-helper_1.0.0-1_all.run
├── rollback-leigod-manual.sh
└── leigod-manual-README.md
```

## 构建

在项目根目录执行：

```sh
./scripts/build-ipk.sh
```

脚本会生成标准 OpenWrt `.ipk` 和供 iStore“手动安装”页面使用的自解压 `.run`。

## 包信息

```text
Package: luci-app-leigod-helper
Version: 1.0.0-1
Architecture: all
Depends: luci-base, ipset, iptables
```

安装包不携带 `/etc/config/leigod_manual`。首次安装且配置不存在时由 `postinst` 创建默认配置；已有配置会保持不变。

## 运行文件

- LuCI 菜单：`服务 → 雷神辅助插件`
- 配置：`/etc/config/leigod_manual`
- 同步服务：`/etc/init.d/leigod-manual-sync`
- 同步脚本：`/usr/local/sbin/leigod-manual-sync`
- LuCI 控制器：`/usr/lib/lua/luci/controller/leigod_manual.lua`
- LuCI 页面：`/usr/lib/lua/luci/view/leigod/manual.htm`

## 回滚

```sh
sh /root/rollback-leigod-manual.sh
```

回滚脚本会优先通过 `opkg remove` 卸载包，再清理兼容残留。用户配置和当前 `target_PC` 不会被立即删除。
