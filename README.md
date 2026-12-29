# 雷神辅助插件源码

安装在 OpenWrt（LuCI）上的雷神加速器辅助工具，在官方雷神插件之外补上一层「可视化的设备管理界面」：把需要加速的局域网设备点选进集合，并实时查看加速任务、代理端口、隧道延迟与 TPROXY 流量。

菜单入口：**服务 → 雷神辅助插件**

![雷神辅助插件界面预览](demo.png)

## 功能特性

- **点选式添加设备**：自动列出当前局域网设备（来自 DHCP 租约与 ARP 表），点击整行或「添加」按钮即可加入加速列表，无需手填 IP。
- **target_PC 自动同步**：后台服务在雷神 PC 加速任务启动时，自动把已选设备与手动 IPv4 写入 `target_PC` 集合；任务停止或设备移除时自动回收。
- **设备状态可视化**：显示在线状态、局域网 Ping 延迟、`target_PC` 命中情况、最近加速速率与最近加速连接。
- **雷神通道质量监控**：解析 `acc_PC.log` 心跳，展示各加速节点的平均延迟、丢包率、累计记录与更新时间。
- **加速概况面板**：雷神 PC 任务状态、工作进程、TCP/UDP 数据代理端口、TPROXY 累计流量与延迟汇总。

## 构建

```sh
./build-ipk.sh
```

脚本会把 `control/` 与 `payload/` 组装成标准 OpenWrt 包结构（`control.tar.gz` + `data.tar.gz` + `debian-binary`），并在 `outputs/` 下生成：

| 产物 | 用途 |
| --- | --- |
| `luci-app-leigod-helper_1.0.0-1_all.ipk` | 标准 `opkg install` 安装包 |
| `luci-app-leigod-helper_1.0.0-1_all.run` | 自解压脚本，供 iStore「手动安装」页面使用 |

`.run` 由 `run-header.sh` 与 `.ipk` 拼接而成，执行时会切出内嵌 ipk 并调用 `opkg install`。

> **目录布局注意**：脚本中的 `ROOT` 取「脚本所在目录的上一级」，并假定源码位于 `src/luci-app-leigod-helper/`、`debian-binary` 位于 `src/`、输出位于 `outputs/`。当前仓库是扁平结构（`control/`、`payload/` 直接放在根目录，且未包含 `debian-binary`）。直接运行前需二选一：
>
> 1. 把本目录按原布局放回 `src/luci-app-leigod-helper/`，脚本放到同级 `scripts/`，并在 `src/` 下补齐 `debian-binary`；
> 2. 或修改脚本中的 `ROOT` / `SRC` / `OUT` 三个变量，使其指向当前的 `control`、`payload` 与输出目录。

## 安装

```sh
opkg install luci-app-leigod-helper_1.0.0-1_all.ipk
```

或使用自解压脚本：

```sh
sh luci-app-leigod-helper_1.0.0-1_all.run
```

## 包信息

```text
Package: luci-app-leigod-helper
Version: 1.0.0-1
Architecture: all
Depends: luci-base, ipset, iptables
```

安装包**不携带** `/etc/config/leigod_manual`。首次安装且配置不存在时由 `postinst` 从默认模板创建（权限 `600`）；已有配置保持原样，升级不会覆盖用户选择。

## 配置项

配置文件：`/etc/config/leigod_manual`

```text
config manual 'config'
	option enabled '1'          # 是否启用自动同步
	option manual_ip ''         # 额外手动 IPv4，多个用逗号分隔
	list selected_macs '...'    # 通过页面点选添加的设备 MAC（十六进制）
```

## 排查

```sh
/etc/init.d/leigod-manual-sync status
tail -f /tmp/leigod_manual_sync.log
ipset list target_PC
```

- 页面无设备：确认设备与路由器在同一局域网、已通过 DHCP 获取地址并产生过流量。
- 设备一直「等待」：确认官方雷神插件的 PC 加速任务已真正启动，且 `ipset list -n` 中存在 `target_PC`。
- 修改配置后不生效：点击「保存&应用」，或手动 `reload` 服务。

## 卸载

```sh
sh rollback-leigod-manual.sh
```

脚本会优先通过 `opkg remove` 卸载包，再清理兼容残留与 LuCI 缓存。**原始雷神插件不受影响**；当前 `target_PC` 集合内容保持不变。用户配置在回滚时会被删除，如需保留请先备份 `/etc/config/leigod_manual`。
