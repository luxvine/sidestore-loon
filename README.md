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

Settings → Health Check。当前 SideStore 构建（0.7.x）**没有 `testTCP 10.7.0.1:49152` 那样的测试行**，整页只有这些字段，按顺序看：

- `Connection Mode` = Local VPN
- `Tunnel Iface IP` = 当前隧道网卡地址（Loon 下是 `198.19.0.1/24`）
- `Tunnel Peer IP` = `10.7.0.1/32`
- `Override Peer IP` = `10.7.0.1`，`Override Status` = **Active**
- `Active Protocol` = **Remote Pairing**
- 下面 `Active Network Interfaces` 里能看到 `lo0 127.0.0.1`，以及当前活动隧道（Loon 时是 `utun4`）

这些都对上只说明「配置被接受」，**不等于链路通**。真正的判据是 **Loon 自己的连接记录**：

1. 保持 Loon 为活动 VPN，SideStore → My Apps → Refresh All
2. 立刻回 Loon 首页的「连接 / 请求」列表，找 `10.7.0.1:49152`

- 出现该条且策略为 **DIRECT**、有上下行字节 → TUN 与规则命中，问题只在 `[Host]` 没改写目标地址
- 完全没有该条 → SideStore 在本地配对文件检查阶段就失败了，压根没发连接，先修 `.rppairing` 再谈回环

（`Tunnel Iface IP` 显示 Loon 自己 utun 的地址是正常的，不会是 `10.7.0.2/30` —— 那是 LocalDevVPN 的指纹，不是失败标志。）

## 常见坑

- Loon 主配置里 `bypass-tun` 通常含 `10.0.0.0/8`，看起来会盖住 `10.7.0.1`。不用改：按 Loon 的优先级规则，掩码不同时范围更小的路由优先，`/32` 会正确生效。
- 插件启用后 testTCP 立刻失败（无路由 / EHOSTUNREACH 之类）：说明该 Loon 版本的 `[Host]` 对 IP 左值没有作用到 TUN 直连，看下方「备选」。
- Loon 设置里确认 Build 号；TF 构建过期（90 天）会整个掉回正式版。

## 备选（都不需要 IP Rewrite）

1. **不经回环，直接指到手机自己的局域网地址**：SideStore 的 `Device IP` 填手机当前 Wi-Fi IP（如 `192.168.10.x`），`RemotePair Port` 填 `49152`，插件可以完全删掉。`remotepairingd` 本来就对局域网开放，本机连自己的接口地址走 lo0。缺点是 IP 随 DHCP 变，且部分 SideStore 版本会拒绝非 `10.7.0.x` 地址。
2. 回退 App Store 的 [LocalDevVPN](https://apps.apple.com/app/localdevvpn/id6755608044)，或 fork 版 `LocalDevVPN-custom.ipa`（修了 iOS 26.4+ 的 /32 对端路由）。
3. 留在保留 IP Rewrite 的 TestFlight 构建（3.5.3(1007)–3.5.4(1027)），用旧插件；TF 90 天到期需重装。

## 实测记录

**2026-12-10，iPhone（iOS 27）+ Loon 3.5.4(1028)（本插件已加载）**

- 插件详情显示 `最低 Loon 版本 3.5.4(1028)`、`Host Map hostmaps(1)`；Connection Config 自动发现 `Tunnel IP 198.19.0.1/24`（Loon 自己的 utun），Health Check 显示 `Override Peer IP 10.7.0.1`、`Override Status Active`、`Active Protocol Remote Pairing` —— 说明插件与本机 VPN 都被 SideStore 认到了。
- 但 `Refresh All` 报：`The current pairing file is invalid or missing. Reason: .rppairing UDID not found`。
- 切回 **LocalDevVPN**（`Tunnel IP 10.7.1.1/32` / `Device IP 10.7.0.1/32`）后，同一操作立即成功，三个 App 全部续到 7 天。

结论与判读：

- `.rppairing` 是 SideStore 通过 Remote Pairing 连接向设备自身 `remotepairingd` **换取/生成**的；连接不通时它的表现就是 `.rppairing UDID not found`。所以这条报错**不能**直接证明 pairing 文件损坏。
- 也就是说：**Loon 这条路当时并没有真正打通**，但也还没到「Host 映射一定无效」的定论——判据是 Health Check 里那条 `10.7.0.1:49152` 的 **testTCP**（上面那次截图没截到这一项）。
- 判定步骤（1 分钟，不破坏现状）：关 LocalDevVPN → 开 Loon → Settings → Health Check 看 `10.7.0.1:49152` testTCP → 记录结果 → 再切回 LocalDevVPN。testTCP 绿说明回环通了，红说明 `[Host]` 的 IP 左值没作用到 `include-tun` 的 TUN 直连。
- 若 testTCP 红，可再试一个变体：把 `[Host]` 右值换成手机自身 Wi-Fi（en0）的地址（设置 → 无线局域网 → 当前网络里看到的 IP，如 `192.168.10.x`），即 `10.7.0.1 = 192.168.10.x`。本机连自己的接口地址走 lo0，不经过 Loon 的 loopback 栈，可绕开对「NE 进程能否连 127.0.0.1」的怀疑；缺点是该地址随 DHCP 变，只适合诊断。

### 追加实测（同日 22:08，Loon 为活动 VPN）

Health Check 该构建的真实字段与结论：

```
Action Required   InvalidPairing(protocol: rppairing, reason: .rppairing UDID not found)
Network Connectivity      ✔ Wi-Fi Active
VPN Tunnel (utun)         ✔ Connected
Device Reachability Ping  ✔ Reachable
Pairing file              ✘ Loaded (Connection down)
```

判读：

- `Pairing file = Loaded` → `.rppairing` **文件在**，不是"文件缺失"，之前的解读要修正；
- `(Connection down)` → SideStore 建立到 `10.7.0.1:49152` 的 remote pairing 连接失败，**TCP 没打通**；
- `Device Reachability (Ping) ✔` 不能当作回环成功的证据，Loon 对进入 TUN 的目的地可能自己代答 ICMP，只证明"包进得来"，不证明"连得上 49152"。
- 即：`include-tun` + 规则命中没问题，卡点在目标地址改写（`[Host]` 是否对 TUN 直连生效）。下一步用 `sidestore-loopback-lan.lpx`（把右值换成 `192.168.10.106`）区分「Host Map 未生效」与「NE 连不上 127.0.0.1」。
- 目前的可用方案仍是 LocalDevVPN（见「备选 2」）。

## 更新记录

- 2026-12-10：Loon 3.5.4(1028) 删除 `[IP Rewrite]`，主插件改为 `[Host]` IP→loopback 映射；旧写法拆到 `sidestore-loopback-legacy.lpx`。
- 2026-12-10：补「实测记录」——Loon 路径在 iOS 27 上未打通（`.rppairing UDID not found`），暂用 LocalDevVPN；待 testTCP 判定。
