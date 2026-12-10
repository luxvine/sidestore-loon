# SideStore × Loon 回环续签插件

用 Loon 在设备内部把 `10.7.0.1:49152` 反射回 `127.0.0.1`，让 SideStore 不开 LocalDevVPN 也能续签（7 天）。

## 结论先说

| 环境 | 能否用 | 用什么 |
| --- | --- | --- |
| Loon TestFlight **3.5.3(1007)** | ✅ 可用 | 本仓库 `sidestore-loopback.lpx`（`[IP Rewrite] ... = reflect`） |
| Loon 正式版 **3.5.4(1028)+** | ❌ 不通 | 已删除 `[IP Rewrite]`，替代写法实测失败，见"失败记录" |
| 不想折腾 | ✅ 最稳 | LocalDevVPN：`Tunnel IP 10.7.1.1/32` / `Device IP 10.7.0.1/32` / 49152 |

## 原理

iOS 的 `remotepairingd` **只监听 `127.0.0.1:49152`**（Apple CoreDevice 设计，Xcode 无线调试走的是 CoreDevice 隧道桥接，不是裸 TCP 连设备端口）。所以：

- 只能由**设备内部的 Network Extension** 把 `10.7.0.1 → 127.0.0.1` 做掉，SideStore 才连得上；
- Loon 3.5.3 的 `[IP Rewrite] 10.7.0.1 = reflect` 正是这个动作；3.5.4 把它删了。

## 安装（Loon 3.5.3）

1. Loon → 配置 → 插件 → `+` → 从 URL 添加：
   ```
   https://raw.githubusercontent.com/luxvine/sidestore-loon/main/sidestore-loopback.lpx
   ```
2. 启用该插件 → 重连 Loon VPN（必须让 Loon 成为活动 VPN）
3. SideStore → Settings → Connection Config：`Device IP` = `10.7.0.1`，`RemotePair Port` = `49152` → Confirm
4. SideStore Settings → Health Check

## 验收

- `Pairing file` = `Loaded (Connected)`
- 3.5.3 构建有 `testTCP` 行：`10.7.0.1:49152` 应通
- `Refresh All` 成功，App 到期时间 +7 天

## 失败记录：3.5.4(1028) 上的替代方案全部不成立

留着这段是为了不再重复试第二遍。三种都实测过：

1. **`[Host] 10.7.0.1 = 127.0.0.1`**（用 3.5.4 新增的 IP 左值 Host Map）→ Health Check 显示
   `Pairing file ✘ Loaded (Connection down)`：文件在，但到 `49152` 的 TCP 没建立。`Device Reachability (Ping) ✔` 不作数（Loon 对进 TUN 的目的地可能自己代答 ICMP）。
2. **`[Host] 10.7.0.1 = 192.168.10.106`**（本机 en0，走内核本地投递）→ 同一原因，无监听端口。
3. **NAS 反射器**（手机 → Loon 分流 → WireGuard → `192.168.10.81:49152` → 回拨手机 `10.66.0.2:49152`）：
   手机侧连入 **11 次全部成功**，回拨 **11 次全部 `ConnectionRefusedError(111)`**。refused 是手机内核回的 RST，说明包确实到了手机、但 `49152` 只在 `127.0.0.1` 上监听——设备外的任何中转（LAN、NAS、公网）都接不到。

**推论**：只有设备内的 NE 才行 → 只有 `[IP Rewrite ... = reflect]`（3.5.3）或 LocalDevVPN / StosVPN 这类本机方案。

## 文件

| 文件 | 用途 |
| --- | --- |
| `sidestore-loopback.lpx` | **主链接**，Loon 3.5.3(1007) 用，`[IP Rewrite] 10.7.0.1 = reflect` |
| `sidestore-loopback-hostmap-3.5.4.lpx` | 3.5.4+ 的 `[Host]` 写法，实测不通，仅存档 |
| `push.sh` | `GH_TOKEN=ghp_xxx ./push.sh` 推送 |

## 更新记录

- 2026-12-10 恢复主链接为 3.5.3 可用的 `[IP Rewrite]` 版本；3.5.4 的 `[Host]` 版本改名存档；删除实测无效的 LAN 变体；补失败记录（含 NAS 反射器 11/11 refused 证据）。
- 2026-12-10 更早：曾改为 3.5.4 `[Host]` 方案并加 LAN 诊断变体，实测均失败。
