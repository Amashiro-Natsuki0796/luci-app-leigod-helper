# 雷神辅助插件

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
| `luci-app-leigod-helper_1.0.0-8_all.ipk` | 标准 `opkg install` 安装包 |
| `luci-app-leigod-helper_1.0.0-8_all.run` | 自解压脚本，供 iStore「手动安装」页面使用 |

`.run` 由 `run-header.sh` 与 `.ipk` 拼接而成，执行时会切出内嵌 ipk 并调用 `opkg install`。

脚本直接以仓库根目录为 `ROOT`，读取根目录下的 `control/`、`payload/` 和 `run-header.sh`。`debian-binary` 会在临时构建目录中动态生成，不需要预先提交该文件；最终产物写入仓库的 `outputs/`。

## 安装

```sh
opkg install luci-app-leigod-helper_1.0.0-8_all.ipk
```

或使用自解压脚本：

```sh
sh luci-app-leigod-helper_1.0.0-8_all.run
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
- 页面显示“已接管”但游戏卡顿：先在官方 **雷神加速器 → 服务控制** 点一次“停止”，再点“开启服务”，等待 App 重新建立 PC 任务。辅助页的“已接管”只表示 IP 在 `target_PC` 中，不等同于雷神隧道当前可正常转发。
- PUBG 大厅前端 `prod-live-front.playbattlegrounds.com.cn` 使用国内 CDN。辅助服务会把当前观测到的节点 `122.188.44.139` 加入 `direct_PC`，避免大厅流量绕经加速隧道；雷神 PC 任务运行期间每轮同步都会重新补充该直连条目。
- VRChat 文件下载使用 CloudFront；实测单连接直连约 255 KB/s，低于雷神普通通道的 800 KB/s，因此不要把 VRChat 文件 CDN 加入 `direct_PC`。

## 卸载

```sh
sh rollback-leigod-manual.sh
```

脚本会优先通过 `opkg remove` 卸载包，再清理兼容残留与 LuCI 缓存。**原始雷神插件不受影响**；当前 `target_PC` 集合内容保持不变。用户配置在回滚时会被删除，如需保留请先备份 `/etc/config/leigod_manual`。
