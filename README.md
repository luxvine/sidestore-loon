# Sidestore Loon Loopback

用 Loon 替代 LocalDevVPN / StosVPN，让 SideStore 在 iOS 上无线续签。

SideStore 刷新时连的是 `10.7.0.1:49152`，LocalDevVPN 的作用就是把这个地址反射回手机自己。**Loon 3.5.3(1007) 起用 `[IP Rewrite] reflect` 实现；但 Loon 3.5.4(1028) 正式版已删除 IP Rewrite 功能**，本仓库的 `sidestore-loopback.lpx` 已改为用 `[Host]` + `include-tun` 的等价实现。

## 两个文件

| 文件 | 适用版本 | 原理 |
| --- | --- | --- |
| `sidestore-loopback.lpx` | **Loon 3.5.4(1028) 及以上，含 App Store 正式版** | `[Host] 10.7.0.1 = 127.0.0.1` 把直连目标改写成本机回环；`include-tun` 只把该地址塞进 TUN；`[Rule]` 强制直连 |
| `sidestore-loopback-legacy.lpx` | 仅 Loon TestFlight 3.5.3(1007)–3.5.4(1027) | 旧写法 `[IP Rewrite] 10.7.0.1 = reflect` |

> 3.5.4 删掉 IP Rewrite 的官方理由：*"删除 IPRewrite 功能（回环功能基于此）是为了暂避苹果的风险（已有相似功能的 app 被下架了）"*。所以新版方案不再依赖反射，改为「目的地映射到 loopback」。

## 硬性前提

- Loon 必须是**手机上的那个**，Mac 版 Loon 的 utun 不属于手机。
- `include-tun` 主配置和插件都可以写；`[Host]` 也可以写在插件里。
- 插件必须在列表里**处于启用状态**（常见假成功：插件在列表里但没勾选 / 没开关）。

## 插件内容

见 [`sidestore-loopback.lpx`](sidestore-loopback.lpx)：

```ini
[General]
include-tun = 10.7.0.1/32
skip-proxy = 10.7.0.1, 127.0.0.1, localhost, *.local
ipv6-vif = off

[Host]
10.7.0.1 = 127.0.0.1

[Rule]
IP-CIDR,10.7.0.1/32,DIRECT,no-resolve
IP-CIDR,127.0.0.0/8,DIRECT,no-resolve
```

- `include-tun` 只接管 `10.7.0.1` 这一个地址，其它流量不受影响。
- `[Host]` 以 IP 为左值是 3.5.4 增强的 Host Map 能力：直连目标改写成 127.0.0.1，端口与载荷不变。
- 目标端口 49152 上的 `remotepairingd` 本来就要接受**局域网**（Mac 无线配对）连入，所以它监听在通配地址上，loopback 同样可达；TLS-PSK 校验与对端 IP 无关。
- `[Rule]` 两条直连规则是保险：只要策略组/远端节点把 `10.7.0.1` 或 `127.0.0.1` 接管，回环就必然失败。若你的订阅规则里已有更靠前的 `IP-CIDR,10.0.0.0/8,PROXY` 之类，请把这两行也加到**主配置**规则最前面（本地规则优先级高于插件规则）。

## 安装

1. Loon → 配置 → 插件 → 右上 `+` → 从 URL 添加，填本仓库 raw 地址：
   `https://raw.githubusercontent.com/luxvine/sidestore-loon/main/sidestore-loopback.lpx`
2. 导入后确认插件**处于启用状态**。
3. 打开 Loon 的开关（或 `loon://on`），状态栏出现 VPN 图标。

## SideStore 设置

Settings → ADVANCED SETTINGS → Connection Configuration：

- `Use Local VPN` 打开
- `User Configuration → Device IP` 填 `10.7.0.1`
- `RemotePair Port` 填 `49152`（或留空走自动发现）
- 右上 Confirm → 应出现 "Changes saved"

## 验收

Settings → Health Check，只看两点：

- `Active Protocol` = Remote Pairing
- `10.7.0.1:49152` 可达（testTCP 通过）

然后 My Apps → Refresh All。

注意：**`Tunnel Iface IP` 会显示 Loon 自己 utun 的地址**，不会是 `10.7.0.2/30` —— 那是 LocalDevVPN 的指纹，不是失败标志。

## 常见坑

- Loon 主配置里 `bypass-tun` 通常含 `10.0.0.0/8`，看起来会盖住 `10.7.0.1`。不用改：按 Loon 的优先级规则，掩码不同时范围更小的路由优先，`/32` 会正确生效。
- 插件启用后 testTCP 立刻失败（无路由 / EHOSTUNREACH 之类）：说明该 Loon 版本的 `[Host]` 对 IP 左值没有作用到 TUN 直连，看下方「备选」。
- Loon 设置里确认 Build 号；TF 构建过期（90 天）会整个掉回正式版。

## 备选（都不需要 IP Rewrite）

1. **不经回环，直接指到手机自己的局域网地址**：SideStore 的 `Device IP` 填手机当前 Wi-Fi IP（如 `192.168.10.x`），`RemotePair Port` 填 `49152`，插件可以完全删掉。`remotepairingd` 本来就对局域网开放，本机连自己的接口地址走 lo0。缺点是 IP 随 DHCP 变，且部分 SideStore 版本会拒绝非 `10.7.0.x` 地址。
2. 回退 App Store 的 [LocalDevVPN](https://apps.apple.com/app/localdevvpn/id6755608044)，或 fork 版 `LocalDevVPN-custom.ipa`（修了 iOS 26.4+ 的 /32 对端路由）。
3. 留在保留 IP Rewrite 的 TestFlight 构建（3.5.3(1007)–3.5.4(1027)），用旧插件；TF 90 天到期需重装。

## 更新记录

- 2026-12-10：Loon 3.5.4(1028) 删除 `[IP Rewrite]`，主插件改为 `[Host]` IP→loopback 映射；旧写法拆到 `sidestore-loopback-legacy.lpx`。
