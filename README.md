# MoonDiscover

**用 MoonBit 发现局域网服务，获取动态地址、端口和属性，并持续跟踪服务变化。**

MoonDiscover 是面向 MoonBit 应用开发者的 IPv4 mDNS 查询端与 DNS-SD 服务浏览、解析库，模块名 `mik1e80/dnssd`，采用 [Apache-2.0](LICENSE) 许可。应用只需知道约定的服务类型，例如 `_http._tcp.local.`，就可以查询实例、目标主机、端口、TXT 属性和 IP 地址，减少手工填写与写死端点的需要。

项目包含纯 MoonBit 协议核心、Native IPv4 组播适配层、命令行工具，以及录制和离线回放功能。**0.3.0** 在 0.2.0 的基础上增加受限 mDNS NSEC、查询恢复和输入资源保护。安装方式、平台及协议验收范围按版本分别说明。

**发现结果未经身份认证。** 名称、TXT、SRV 和地址都可能由同链路设备伪造；连接前执行自己的地址/端口许可和 TLS、配对等认证策略。来源白名单也不是身份认证。[安全模型](docs/security-model.md)说明输入、文件和连接的责任边界。

[项目作用](#项目作用) · [版本选择](#版本选择) · [安装与构建](#安装与构建) · [命令行使用](#命令行使用) · [作为库使用](#作为库使用) · [使用边界](#使用边界) · [常见问题](#常见问题) · [验证与文档](#验证与文档)

## 项目作用

### 解决什么问题

局域网服务可能因 DHCP、重启或动态分配而改变地址和端口。MoonDiscover 让应用按“服务类型 → 实例 → 主机与端口 → 地址”取得当前发现结果，并在记录变化时收到事件。

- **mDNS**：在本地链路上使用组播传递 DNS 查询和响应。
- **DNS-SD**：通过 PTR、SRV、TXT 等记录描述服务实例、端点与属性。
- **MoonDiscover**：实现本项目支持的报文处理、TTL 缓存、服务聚合、查询调度和事件生命周期；Native 层负责真实网络收发。

例如，你知道局域网内有一个发布了 `_http._tcp.local.` 的受控 HTTP 服务，却不知道它当前监听哪个端口。MoonDiscover 可以取得它的实例、SRV 端口和地址，再由你的 HTTP 客户端连接。发现本身不会创建、发布或启动这个 HTTP 服务。

### 适合哪些场景

| 场景 | 应用如何使用 | 对应入口 |
| --- | --- | --- |
| 本地开发工具、测试设备的 HTTP 连接 | 订阅约定类型，根据 TXT 筛选实例，使用发现的地址和动态端口 | [HTTP 示例](examples/http_connect/main.mbt) |
| 桌面伴随程序或设备面板 | 维护服务列表，响应新增、解析完成、属性更新、暂不可用和移除 | [连续事件示例](examples/watch_events/main.mbt) |
| 指定类型的局域网服务盘点 | 浏览一个或多个已知类型，逐行输出 JSON，交给其他程序处理 | CLI `browse` |
| 故障复现、协议调试与教学 | 保存原始响应和时间，在没有网络时重放同一输入 | `--record`、`replay`、[离线页面](examples/browser_replay/README.md) |
| 自定义运行时或传输适配 | 自行提供时钟、scope、收包与发包逻辑 | 纯核心 `Engine` 和 `Replay` |

盘点范围由调用方订阅的类型决定，目前没有自动枚举整个局域网所有服务的功能。完整场景见 [项目说明](docs/submission.md)。

### 工作方式

```mermaid
flowchart LR
  P[局域网中已有的服务发布者] <-->|IPv4 mDNS 组播| N[Native Browser]
  N <--> E[纯 MoonBit Engine]
  E --> S[快照与生命周期事件]
  S --> A[你的应用或 CLI]
  N --> T[JSONL 录制]
  T --> R[离线 Replay]
  R --> E
```

根包不依赖系统 socket。Native Browser 将系统接口、单调时钟和网络收发接到同一个核心；浏览器 JavaScript 示例处理离线录制，不扫描局域网或发送待发查询。

## 版本选择

**0.3.0** 提供受限 mDNS NSEC、负缓存、查询抑制和到期恢复，并包含此前的来源、资源保护和恢复改进。下表保留 0.1.0 与 0.2.0 的版本对照。[0.3.0 验收与发布记录](docs/release-acceptance-0.3.0.md) · [变更记录](CHANGELOG.md)

2026-11-06 又补充了[高频输入保护](docs/resource-protection.md)、查询轮换、版本化视图、广告端点筛选、来源观察、[独立进程回放预算](docs/replay-isolation.md)及三类状态变异测试。最新证据和未完成验证见[第四轮落实记录](docs/security-review-20261106.md)。这些改进已纳入 0.3.0。

| 项目 | Mooncakes `0.1.0` | Mooncakes `0.2.0` |
| --- | --- | --- |
| 获取方式 | `moon add mik1e80/dnssd@0.1.0` | `moon add mik1e80/dnssd@0.2.0`；源码标签 `v0.2.0` |
| 基础能力 | 名称/TXT、有限 codec、缓存、聚合、QM、browse/resolve、Native IPv4、CLI、录制/回放 | 包含基础能力及后续修复 |
| 子类型浏览 | 未实现 | 已实现，专项核心用例通过；Linux Avahi 子类型专项已通过 |
| Known-Answer | 有界单包 | 最多 64 包，增加容量边界、普通 QM 降级与诊断修复；Engine 实际出站字节另由独立测试解析器验收，Linux UDP 与独立测试解析器专项已通过 |
| SRV 候选 | 基础解析 | 按优先级与固定种子权重顺序提供候选列表，详见 [选择契约](docs/srv-selection.md) |
| 输入与 Native 生命周期 | 不包含后续修复 | DTO 缓存接纳原子校验；稳定传输错误代码和关闭行为回归 |
| 容量与异常 PTR flush 修复 | 不包含后续修复 | 已修复并加入回归 |
| 逻辑状态观测 | 不包含后续 `Engine.stats()` 扩展 | 提供缓存、服务、查询和队列等计数 |
| 验证范围 | Windows 同机独立 zeroconf 发布者、实际注册表消费 | 另有同 Linux VM 的 Avahi 闭环与新增核心回归 |

`v0.1.0` 固定到发布源码 `2b922d6`，标签和归档保持原样。[GitHub Release](https://github.com/mik1e80/moonbit-mDNS-DNS-SD-/releases/tag/v0.1.0) 提供已校验的模块 ZIP；[注册表消费报告](docs/evidence/consumer-registry-20261024.json)保存下载散列及安装文件匹配结果。

`v0.2.0` 固定到 `aaf6ced`，[新 Release](https://github.com/mik1e80/MoonDiscover/releases/tag/v0.2.0) 的模块 ZIP 与 Mooncakes 下载归档一致。新工程的注册表消费、新 API、Native 构建/开关及 187 个安装文件核对均通过，详见[发布记录](docs/evidence/release-0.2.0-20261101.json)。

新接入使用 `0.3.0`。旧版与当前源码的能力差异见 [CHANGELOG](CHANGELOG.md) 和 [支持矩阵](docs/SCOPE.md)。验收入口见[十一月项目验收对照](docs/submission.md)。

## 安装与构建

### 在已有 MoonBit 工程中安装发布包

```text
moon add mik1e80/dnssd@0.3.0
```

| 导入入口 | 用途 | 环境要求 |
| --- | --- | --- |
| `mik1e80/dnssd` | 名称、TXT、报文、Engine、事件、Replay | 无系统网络依赖；可用于 JS 离线处理 |
| `mik1e80/dnssd/src/native` | 真实 IPv4 组播 socket 和 Browser | Native 后端及系统 C 工具链 |

已发布的 0.3.0 使用 `moonbitlang/async@0.22.5`，当前 `main` 使用 `0.22.6`。消费工程若直接导入 async 包，应将它作为自己的依赖声明。精确公共 API 见 [根包接口](pkg.generated.mbti)、[Engine 接口](src/engine/pkg.generated.mbti)和 [Native 接口](src/native/pkg.generated.mbti)；main 的接口文件描述开发源码。

如果 Windows 构建已发布的 0.3.0 时出现 `EINVAL` 重复定义警告，在消费工程中执行 `moon add moonbitlang/async@0.22.6`，并用 `moon tree` 确认两条依赖路径都选择 0.22.6。独立工程已复核 Native 构建与 NSEC 到期后的查询恢复。[验收记录](docs/release-acceptance-0.3.0.md#2026-11-29-注册表依赖兼容复核)

### 获取开发源码

```text
git clone https://github.com/mik1e80/MoonDiscover.git moondiscover
cd moondiscover
```

开发与 CI 固定使用 `moonc v1.0.0-rc1+3c0520448`，依赖 `async 0.22.6`。版本和 Windows 归档校验值见 [toolchain.json](toolchain.json)。

#### Windows / PowerShell

构建 Native 前需要 Visual Studio C++ 构建工具和 Windows SDK。首次准备需要网络；仓库脚本把固定 MoonBit 安装到项目 `.tools/moon`，不替换全局安装。

```powershell
.\scripts\bootstrap.ps1
.\scripts\moon.ps1 run examples/encode_query --target js --frozen
.\scripts\moon.ps1 build cmd/moondiscover --target native --frozen
```

离线示例只编码、解码 QM 查询，不要求有服务在线。Windows CLI 位于：

```text
_build/native/debug/build/cmd/moondiscover/moondiscover.exe
```

#### Linux

需要可用的 C 编译工具链。以下安装和构建方式与 Linux CI 一致，使用当前用户的 `~/.moon`：

```bash
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash -s -- '1.0.0-rc1+3c0520448'
export PATH="$HOME/.moon/bin:$PATH"
moon update
moon build cmd/moondiscover --target native --frozen
./_build/native/debug/build/cmd/moondiscover/moondiscover --help
```

Avahi 和 python-zeroconf 是互操作实验中的独立发布者，不是 MoonDiscover 浏览器的运行时依赖。实时浏览要求网络中确有发布对应类型的服务。

## 命令行使用

下面以 PowerShell 为例。**把 `192.168.1.10` 换成本机活动网卡的 IPv4 地址**；它不是待发现服务的地址或网关。Linux 使用构建出的同名二进制和相同参数。

```powershell
$cli = '.\_build\native\debug\build\cmd\moondiscover\moondiscover.exe'
& $cli --help
& $cli --version
```

### 1. 检查本机接口和共享绑定

```powershell
& $cli doctor --interface 192.168.1.10
```

`doctor` 打开两个共享绑定 socket，输出接口索引与检查结果。成功说明本地接口与绑定路径可用，不能证明组播响应可达，也不证明网络中已有对应服务。

### 2. 浏览指定类型

```powershell
& $cli browse --interface 192.168.1.10 --service _http._tcp.local. --duration-ms 5000
```

用逗号可在同一次运行中订阅多个类型：

```powershell
& $cli browse --interface 192.168.1.10 --service '_http._tcp.local.,_ipp._tcp.local.' --duration-ms 10000
```

main 支持子类型。下面只观察声明了相应子类型成员关系的 HTTP 实例，返回身份仍属于基础服务类型：

```powershell
& $cli browse --interface 192.168.1.10 --service _printer._sub._http._tcp.local. --duration-ms 5000
```

服务类型由你的业务约定；示例名称不会自动发布服务。订阅 `_ipp._tcp.local.` 也不代表本项目实现了打印协议客户端。

### 3. 解析已知实例

```powershell
& $cli resolve --interface 192.168.1.10 --instance 'Demo._http._tcp.local.' --duration-ms 5000
```

把 `Demo...` 换成实际完整实例名。该路径直接查询指定实例，不依赖先收到 PTR。未在窗口内解析完成时返回非零退出码；`browse` 空结果只表示窗口内未观察到服务。

CLI browse/resolve 的时长范围为 `1..3600000` 毫秒，默认 5000。CLI 使用有限运行窗口；应用中管理订阅生命周期可使用 Browser API。

### 4. 录制与离线回放

```powershell
& $cli browse --interface 192.168.1.10 --service _http._tcp.local. --duration-ms 5000 --record trace.jsonl
& $cli replay --file trace.jsonl
```

`resolve` 也支持 `--record`。录制保存配置、随机种子、命令、时间和原始接收报文，正常完成后写入文件。请先创建目标父目录；强制终止进程可能无法得到完整录制。

回放不需要接口或在线服务，不会发送输出中的 `outbound` 报文。有 `config` 首帧时自动恢复种子；显式 `--seed` 必须与配置一致。相同输入、时间和种子可复现同一核心的结果，不代表服务当前仍在线。

无需实网即可加载受控样本：

```powershell
& $cli replay --file fixtures/live-20261024.jsonl
```

录制可能包含同接口其他服务的名称、地址和 TXT，分享前应检查。公开 fixture 已筛选为本项目受控服务相关报文，来源见 [fixtures](fixtures)。main 还提供脱敏事件摘要：

```powershell
.\scripts\moon.ps1 run cmd/moondiscover --target native -- redact --file trace.jsonl
```

摘要只保留固定事件类型、完整性和数量，删除名称、scope、端点、TXT、原始包及诊断原文；失败时不回显私密输入。摘要不能回放，序列与数量仍可能透露活动模式，不保证匿名。

### 5. 理解 JSONL 输出

CLI 向 stdout 实时逐行输出 JSONL，可保存或交给程序解析。服务事件中的 `service` 包含：

| 字段 | 含义 |
| --- | --- |
| `scope` | 当前接口/网络运行范围；同名实例跨 scope 不合并 |
| `service_type`、`instance`、`instance_label` | 基础类型、可逆实例名、用于展示的首标签 |
| `target`、`port`、`addresses` | 当前发现的主机、端口和地址；尚缺的值可能为 null/空数组 |
| `txt_entries_hex` | 原始 TXT 条目十六进制，保留任意二进制内容 |
| `complete`、`missing` | 当前记录链是否完整，以及缺失/冲突项 |
| `remaining_ttl_ms` | 当前快照的剩余缓存有效期 |

| 事件 | 含义与调用方处理建议 |
| --- | --- |
| `seen` | 首次观察实例，可能为部分状态，可先显示在列表中 |
| `resolved` | 记录链首次完整，可按业务规则选择连接候选 |
| `updated` | 内容变化，重新评估 TXT、端点或连接候选 |
| `unavailable` | 已观察实例失去完整性，暂缓依赖完整端点的操作 |
| `removed` | 不再属于当前观察结果，按原因更新列表 |
| `diagnostic` | 解析、容量、队列或查询降级信息，查看 `code` / `detail`；代码表见[诊断目录](docs/diagnostics.md) |
| `resolve_timeout` | 指定实例的初次解析超时 |

重复响应或仅刷新 TTL 不单独制造内容更新事件。CLI 还会输出 `summary`、录制结果或 `error`；回放也可能输出订阅和待发查询。按 `event` 分派，不能假定每行都有 `service`。完整定义见 [JSON 序列化](src/replay/json.mbt)。

## 作为库使用

### 纯核心：无需网络的最小例子

在消费包 `moon.pkg` 导入根包，下面为可执行包配置：

```text
import {
  "mik1e80/dnssd",
}

pkgtype(kind: "executable")
```

`main.mbt`：

```moonbit
fn main raise {
  let name = @dnssd.DnsName::from_utf8_labels(["_http", "_tcp", "local"])
  let packet = @dnssd.qm_query(name, 12)
  let decoded = @dnssd.decode_packet(packet)
  println(
    "QM PTR query: \{decoded.questions[0].name.to_presentation()} (\{packet.length()} bytes)",
  )
}
```

与 [examples/encode_query](examples/encode_query/main.mbt) 一致，可用 JS 后端运行。它仅构造和读取查询；实际发现应使用 Native Browser 或为 Engine 接入自己的传输。

### Native：订阅真实网络事件

完整示例使用 [watch_events 的包配置](examples/watch_events/moon.pkg)，导入根包、`src/native`、async/stdio/socket/env，并限定 Native 后端：

```moonbit
async fn main {
  let args = @env.args()
  guard args.length() == 3 else {
    fail("usage: watch_events <interface-ipv4> <service-type>")
  }
  let interface = @socket.Addr::parse(args[1] + ":0")
  guard !interface.is_ipv6() else { fail("IPv4 required") }
  let browser = @native.Browser::open(interface.ip())
  defer browser.close()
  let _ = browser.browse(@dnssd.DnsName::parse(args[2]))
  browser.run(5000, event => {
    @stdio.stdout.write(@dnssd.event_json(event).stringify() + "\n")
  })
}
```

在仓库根目录运行这个五秒示例：

```powershell
.\scripts\moon.ps1 run examples/watch_events --target native --frozen -- 192.168.1.10 _http._tcp.local.
```

Browser 提供 `browse`、`resolve`、`cancel`、同步有界 `poll`、异步 `run`、`snapshots` 和幂等 `close`。保存 browse/resolve 返回的订阅 ID，以便取消。`run` 结束、错误或异步取消时关闭 Browser；再次观察需要重新打开。同步轮询调用方应持续 poll 并负责 close；不要在同一个 Browser 上并发驱动 poll/run。

库的 resolve 超时覆盖初次解析；成功后继续订阅变化，直到 cancel/close。HTTP 示例按 TXT demo token 选择受控服务，并仅连接显式选择的本机 IPv4 上广告的动态端口。token 不是认证凭据；示例用于同机受控实验，其他应用应制定自己的连接和认证策略。

main 的 Native 入站来源限制可这样配置（0.2.0 没有这些新增 API）：

```mbt nocheck
let policy = @native.IngressPolicy::new(
  allowed_sources=[@native.SourceNetwork::new(0xc0a80100U, 24)],
  require_ip_ttl_255=true,
)
let browser = @native.Browser::open(0xc0a80117U, ingress_policy=policy)
```

CLI 对应 `--allow-source 192.168.1.0/24,10.0.0.8/32 --require-ttl 255`，可附于 browse/resolve。默认允许正确接口上的 mDNS 组播响应，包括叠加子网；严格 TTL 模式在缺少接收 TTL 时也拒绝。来源规则只检查发包者，不限制记录中广告的地址；完整语义见[安全模型](docs/security-model.md)。

实时速率可用 `--packet-rate 256 --source-rate 64` 配置，0 显式关闭。连接端用 `snapshot.endpoints((address, port) => address == approved_ip && port == approved_port)` 按应用预先配置的地址和端口许可单独筛选，默认只返回 IPv4；通过筛选仍不代表认证。异步界面可用 `state_view` / `poll_batch` 整体替换，并丢弃旧版本的排队工作。网络环境变化时调用 `notify_network_changed()` 关闭旧代次，再打开对象并恢复订阅，详见[行为契约](docs/behavior-contract.md)。

### 自行集成 Engine

Engine 不读取系统网络或时钟。自定义集成需要完成以下闭环：

1. 创建 Engine，设置所需容量和随机种子。
2. 调用 `browse` 或 `resolve`，提供明确 scope 和单调 `Int64` 毫秒时间。
3. 用 `ingest` 输入收包；按 `next_deadline()` 推进 `advance`，没有收包时也要处理定时器。
4. 取尽 `poll_outbound()`，连续发送到对应 scope；Known-Answer 分包整组发完后再改变输入或时间。
5. 取事件、读取 `snapshots()`；取消或结束时调用 `cancel` / `close`。

scope 代表接口和网络代次，不是实例的永久全局 ID；换网时不要复用旧 scope 合并缓存。时间不能倒退；标签字节、二进制 TXT 与缺失状态应按模型处理。

main 的 `Engine.stats()` 提供逻辑数量和丢事件计数，**不表示字节内存或进程 RSS**。签名见 [Engine 接口](src/engine/pkg.generated.mbti)，详细契约见 [模型说明](docs/model.md)。

### 在浏览器离线查看录制

```powershell
.\scripts\build-replay.ps1
python -m http.server 8000 --bind 127.0.0.1 --directory .tools/browser-replay
```

打开本机 `http://127.0.0.1:8000` 加载 JSONL，分别查看事件与待发查询；也可直接打开生成目录的 `index.html`。页面不上传输入，不需要 npm/CDN，不具备浏览器内真实 mDNS 收发能力。详见 [离线页面说明](examples/browser_replay/README.md)。

## 使用边界

本节主要描述当前 main；已发布 0.1.0 的差异以版本表和历史发布说明为准。

### 网络与协议

| 项目 | 当前范围 |
| --- | --- |
| 发现域 | 显式订阅 `_服务._tcp.local.` / `_服务._udp.local.`；main 支持 `子类型._sub.基础类型` |
| 真实传输 | 指定本机接口的 IPv4 QM 组播；UDP 5353、目标 `224.0.0.251` |
| Native 接纳来源 | 源端口 5353、目标为上述组播地址、入站接口与所选接口一致 |
| 地址记录 | 解码和聚合 A / AAAA；AAAA 不等于 IPv6 组播传输或已验证 IPv6 连接 |
| 支持记录 | PTR、SRV、TXT、A、AAAA。开发版另支持受限 NSEC。未知 RR 有界保留或跳过 |
| 缓存 | scope 隔离、TTL、goodbye 一秒宽限、flush 近期分包保护；main 忽略 DNS-SD PTR 异常 flush 位 |
| 冲突记录 | SRV 汇集同范围未过期 RRSet，按优先级与固定种子权重顺序公开候选；替换遵循 cache-flush 宽限。多个冲突 TXT 仍保持未完成 |
| 接口变化 | 接口失效或地址/索引变化报错，不自动迁移到新接口 |
| 异步实现 | 短周期协作轮询，尚未接入系统原生异步 fd 事件源 |

当前没有服务发布者、探测/重命名、完整普通 DNS 递归解析器、QU/单播接收、IPv6 组播、自动接口切换、跨子网发现/反射器、后台守护进程或自动枚举所有类型。codec 能处理一种 RR，不代表相关完整协议功能已实现。

### 查询端协议职责与否定响应

**0.3.0** 面向本地开发工具、桌面设备面板及按约定类型查找服务的应用。核心职责包括 IPv4 QM 查询和重传、Known-Answer 与有界分包、PTR/SRV/TXT/A/AAAA 聚合、子类型、TTL/goodbye/cache-flush、生命周期事件，以及 NSEC 否定响应的接收、负缓存、查询抑制和过期恢复。Native 负责实际收发，CLI 提供操作入口，JS 示例提供离线回放。

受限 NSEC 使用窗口 0、1–32 字节位图，接受不同的 Next Domain Name，单条忽略扩展或畸形记录。负证据按 scope/name/IN/type 隔离并受 TTL 和容量限制，正向记录优先，共享 PTR 继续查询。只有 A 仍可满足地址要求。明确否定 TXT 按空属性处理，未获答复仍为未知。SRV 或地址不足时快照保持部分状态。应用通过 `Engine.is_negative(scope, name, type)` 或 `Browser.is_negative(name, type)` 检查当前否定证据。详见 [否定响应](docs/negative-response.md)。

协议依据为 RFC 1035（DNS 字段/压缩）、2782（SRV）、6762（mDNS 查询与缓存）、6763（DNS-SD），及 RFC 4034 §4.1 的 NSEC 格式。以[逐条符合性矩阵](docs/rfc-conformance.md)为准；接收 ID/AA/TC 忽略规则依 RFC 6762 §18，不因顾问概述而额外拒绝结构完整响应。项目不提供 DNSSEC 签名验证、NSEC3，也没有 IETF 认证；必要查询端行为仍须逐条验收，不能由一个功能测试推断整份 RFC 合规。

开发版部分支持 RFC 6762 §7.3。同一 scope 中，满足 Known-Answer 子集条件的单问题 IN QM 可让临近的普通查询短暂延期一次。刷新和 TC 续包沿用原调度，来自查询的记录只做比较。Native 将绑定地址的查询回环排除。完整约束见 [行为契约](docs/behavior-contract.md)。

### 许可证与使用责任

源码采用完整 [Apache License 2.0](LICENSE)，允许按许可使用、修改和分发；再分发须保留许可及适用声明、标明修改，并遵守许可中的专利、商标及免责条款。本项目不另加禁止商业用途等冲突限制。运行依赖 `moonbitlang/async@0.22.6` 的安装 LICENSE 为 Apache-2.0；工具链/core 单独分发并保留自身声明。Avahi、python-zeroconf 仅为独立测试进程，不作为运行时链接或捆绑代码。协议参考不等于复制第三方实现；当前未提取 RFC Code Components，今后提取须附 RFC 要求的 Simplified BSD 文本。来源、依赖和再分发核对见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES) 与[许可说明](docs/license-compliance.md)。这些说明不承诺未经审查的未来依赖没有许可冲突。

### 数据与资源上限

| 资源 | 当前 main 的限制或默认值 |
| --- | --- |
| DNS 标签/完整名称 | 每标签 1..63 字节；完整 mDNS wire 名称最多 256 字节，含根终止字节 |
| 单 DNS 报文 | 最多 9000 字节；问题和 RR 合计最多 256；单名称解码步数受限 |
| TXT 模型 | 单条最多 255 字节，总 RDATA 最多 65535；可表示不等于能放入一个 UDP 报文 |
| Known-Answer burst | 最多 64 包；首包 255 条、后续每包 256 条，默认最多 16383；另受字节限制 |
| Engine 缓存/服务 | 默认 2048 条记录 / 512 个服务，可配置上限分别为 16384 / 4096 |
| Engine 事件/查询任务 | 默认各 256，可配置上限分别为 16384 / 8192 |
| 订阅/待发问题 | 每个 Engine 最多 64 个订阅；待发问题队列最多 64 项 |
| CLI 录制/回放 | 8 MiB / 10000 帧；Replay 单行最多 32768 字符，时间为不递减的精确 JSON 整数 |
| 浏览器回放页面 | 另有 20000 条输出上限，较大文件优先用 CLI |

main 自定义 `query_packets` 包预算时数量上限为 `max_packets * 256 - 1`。wire 编码超限报错，不返回截断序列；Engine 对合法问题发送无 Known Answers 的普通 QM，并输出 `known_answer_limit`。问题无效则输出 `query_invalid` 后继续其他问题，Replay 在当前帧输出诊断。

纯 Engine 集成在分包尚未取尽时改变输入/时间或取消，会清除未发分包并诊断。事件队列溢出产生 `event_overflow`，应从 `snapshots()` 重新同步；服务容量不足时 main 保留仍有效的已公布实例，诊断省略的新增项。资源计数不是大规模并发或长期运行保证。

### 发现结果的含义

- `complete=true` 表示当前缓存记录链满足本实现要求，不代表目标一定可连接、HTTP 请求成功或设备身份可信。
- TTL 到期表示缓存证据失效；观察窗口无结果表示该窗口未发现，不能直接等同设备离线。
- 名称保留原始标签及标签内的点，仅折叠 ASCII 大小写。构造实例时优先传入已划分标签，不要机械按点拆展示名。
- TXT 可能包含二进制；JSON 十六进制保留原条目，应用仍应校验自己使用的键和值。
- 同 scope 的多个订阅共享身份；跨 scope 同名实例独立，应用应连同 scope 标识列表项。
- 连接认证、访问控制、重试和超时由业务应用负责。HTTP 示例的 demo token 仅作受控测试筛选，不是身份认证。

### 平台与证据范围

| 环境 | 已有证据 | 不能外推的结论 |
| --- | --- | --- |
| Windows Native | 同机独立 python-zeroconf 发布者；发现、动态端口 HTTP、TXT 更新、goodbye、取消和回放 | 不等于第二设备互通 |
| Linux Native / main | 同 Ubuntu VM 的 Avahi 守护进程，八项真实 IPv4 组播闭环 | 不回填为 0.1.0 Linux 包验收；不等于跨设备 |
| JS 核心/离线浏览器 | 核心冒烟、独立消费、回放和页面回调 | 不等于浏览器实时局域网扫描 |
| 其他环境 | 部分核心用例曾在 Wasm/Native 运行，详见验证记录 | macOS 实测系统 Bonjour 公告与 Engine 兼容，Native Browser 尚未适配 |

已发布 0.3.0 在同机 IPv4 组播验证了 NSEC 到期后恢复查询。双 Browser 的 1 小时同机复跑中，两只随 Browser 打开的文件句柄均释放。进程仍保留两对线程与事件句柄，50 轮启停的后 25 轮计数稳定。Apple Bonjour POSIX 已在 Linux 隔离链路实测浏览、解析和 TC，macOS 系统 Bonjour 的 IPv4 公告也已由 Engine 完整解析。macOS Native Browser、Windows 安装版 Bonjour、第二设备、6 小时和多主机压力仍待验证。[Bonjour 实测](docs/tc-interop.md#macos-系统-bonjour-的-ipv4-公告)。[实测](docs/release-acceptance-0.3.0.md#2026-11-26-windows-句柄复核)。子类型与多包 Known-Answer 已有专项核心验收；Known-Answer 还通过独立测试解析器检查 Engine 实际生成的完整报文，另有 Linux UDP 与 Avahi 子类型专项证据。专项范围与原始报告见[专题验证](docs/specialized-interop.md)。50/200/500 个合成服务已有三轮单机性能观察，数据范围见[报告](docs/performance.md)，不构成通用性能或峰值资源保证。

## 常见问题

一分钟演示：[实际 CLI 离线回放视频](docs/media/moondiscover-demo-20261101.webm)（60 秒，1280×720，约 1 MiB）。[来源与元数据](docs/demo/README.md)说明命令、公开录制、源码提交和视频散列；画面不代表实时扫描。

[![MoonDiscover 离线回放演示](docs/media/moondiscover-demo-20261101.png)](docs/media/moondiscover-demo-20261101.webm)

| 现象 | 建议检查 |
| --- | --- |
| `doctor` 失败 | 接口是否为本机当前 IPv4、接口是否可用；检查错误和共享 5353 绑定条件 |
| `doctor` 成功但没有服务 | 是否有对应发布者、类型/网卡是否正确、防火墙/VPN/访客网络/AP 隔离是否阻断组播，适当延长观察窗口 |
| 只有 `seen` 或 `complete=false` | 查看 `missing`，等待 SRV/TXT/地址，检查冲突诊断；不要连接空端点 |
| 其他工具可见，本项目不可见 | 核对组播/单播、接口、发现域和类型是否受支持；录制受控报文后分析 |
| 中文名或实例里有点 | 用 `DnsName::from_utf8_labels` / `from_labels` 保留边界；CLI 使用 DNS presentation 转义 |
| TXT 看起来像十六进制 | `txt_entries_hex` 保存原始字节；按业务协议解码，不强制将所有值解释成 UTF-8 |
| `event_overflow` | 加快事件消费，从 `snapshots()` 重建列表，按需要调整容量 |
| 安装 0.1.0 后没有 main 的 API | 核对版本表和实际依赖，不把开发文档的新能力当作发布包能力 |

提交 [GitHub Issue](https://github.com/mik1e80/MoonDiscover/issues)时，优先提供版本、平台、接口选择、命令、诊断和经过检查的受控录制。

## 验证与文档

Avahi 与 python-zeroconf 的 Linux 同机 IPv4 组播实验覆盖立即 TC 续包、连续 TC 重新计时，以及两个至十三个和十六个查询器。隔离虚拟链路上用单个、五至十二个及十六个查询器验证 python-zeroconf 遇到指定 TC 续包丢失或迟到时的回包。另用单查询器验证响应方向连续两次丢包、恢复后重新查询、固定延迟和随机丢包，并实测生产 Browser 在两次响应丢失后的自动重试。十二查询器叠加响应方向故障时也已实测丢包、恢复后重新查询和固定延迟。另有十二个生产 Browser 在随机响应丢包下的重试和恢复证据，以及生产 Browser 在 PTR 与 SRV、TXT、IPv4 地址分包乱序时的缓存和聚合验证。另验证单查询器的查询方向随机丢包，以及单个和十二个生产 Browser 在该故障下的重试和恢复。双向各配置 50% 随机丢包时也验证了两种规模的重试，单 Browser 有四轮未在观测窗口内完成解析。单 Browser 的 30s 复测以及十二 Browser 的重叠突发丢包实验均有逐轮记录。60s 单 Browser 复测确认了 30s 后自动重试和恢复的样本，十二 Browser 也完成了 5s 重叠突发丢包恢复实验。120s 单 Browser 复测中，三轮在约 63 秒自动重发，一轮随后恢复，两轮到期仍未完成。十二 Browser 的 10 秒重叠突发丢包实验三轮均为 12/12 完整解析。240s 单 Browser 复测八轮均完成，一轮在 127.089 秒自动重发并在 127.161 秒完整解析。十二 Browser 的 20 秒重叠突发丢包三轮均为 12/12 完整解析。480s 单 Browser 复测中，独立随机样本八轮有七轮完整解析，一轮在约 255 秒重发后到期仍未解析。固定种子补充轮在 255.172 秒完整解析。十二 Browser 的 40 秒重叠突发丢包三轮均为 12/12 完整解析。960s 单 Browser 复测中，独立随机样本八轮有七轮完整解析，一轮在 511.094 秒自动重试后到期仍未解析。固定种子补充轮在 511.123 秒完整解析。十二 Browser 的 80 秒重叠突发丢包三轮均为 12/12 完整解析。1920s 单 Browser 复测中，独立随机样本八轮有七轮完整解析，一轮在 1023.085 秒自动重试后到期仍未解析。固定种子补充轮在 1023.138 秒完整解析。十二 Browser 的 160 秒重叠突发丢包三轮均为 12/12 完整解析。另有 Avahi 隔离链路 TC 续包故障证据。单 Browser 在受控的 1930 秒查询中断后，两轮均在约 2047 秒自动重试并完成解析。双向各 50% 随机丢包的 24 次独立补测均在约 511 秒内恢复，固定种子补测约 1023 秒恢复。Windows 已在同机物理 Wi‑Fi 和虚拟隧道验证 TC 续包遗漏与乱序，Windows 内核链路故障和跨设备仍待测。实际结果、实验条件与跨设备待验证项见 [TC 互通实验](docs/tc-interop.md)。

[库接入与 CLI](docs/usage.md) · [模型](docs/model.md) · [0.3.0 预发布验收](docs/release-acceptance-0.3.0.md) · [维护路线](docs/maintenance-roadmap-2026.md) · [安全报告](SECURITY.md)

最近代码加固的 [轻量 CI](https://github.com/mik1e80/moonbit-mDNS-DNS-SD-/actions/runs/40654335009)对应 `82a5297`，45 项 JS smoke 及其余轻量步骤成功；同提交 [Linux Avahi 检查](https://github.com/mik1e80/moonbit-mDNS-DNS-SD-/actions/runs/40654334969)八项通过。历史 [Windows 报告](docs/evidence/windows-live-20261024.json)对应 `f2baff7`，[Linux 存档](docs/evidence/linux-avahi-20261028.json)对应 `a8703be`，不混作同一版本全平台证明。

按变更运行相关文件和过滤器即可。例如只检查第一阶段的 Known-Answer 边界与回放：

```powershell
.\scripts\moon.ps1 test src/wire/known_answer_limits_test.mbt src/engine/known_answer_fallback_test.mbt src/engine/query_invalid_wbtest.mbt src/replay/replay_test.mbt --target js --frozen --filter 'smoke:*'
```

不要求每一步全量运行所有后端。更多证据和操作说明：

| 文档 | 内容 |
| --- | --- |
| [支持范围](docs/SCOPE.md) / [协议矩阵](docs/protocol-matrix.md) | 按版本、协议、环境划分能力 |
| [安全模型](docs/security-model.md) / [行为契约](docs/behavior-contract.md) | 不可信输入、Scope、事件、资源退化与恢复 |
| [解析契约](docs/dnssd-resolution-contract.md) / [RFC 对照](docs/rfc-conformance.md) | 完整解析条件、条款、测试与有意简化 |
| [验证记录](docs/verification.md) / [开发指南](docs/development.md) | 测过什么、复现方法、轻量开发 |
| [模型说明](docs/model.md) | 原始字节、快照、时间、生命周期 |
| [HTTP 示例](examples/http_connect/main.mbt) / [事件示例](examples/watch_events/main.mbt) | 真实调用方式 |
| [浏览器离线回放](examples/browser_replay/README.md) | 加载、查看、复现 JSONL |
| [性能记录](docs/performance.md) / [生态对比](COMPARISON.md) | 测量范围与项目定位 |
| [当前进度](docs/progress.md) / [后续路线](docs/development-roadmap.md) | 已完成与仍待验收的工作 |
| [变更记录](CHANGELOG.md) / [0.1.0 发布说明](docs/release-0.1.0.md) | 版本差异及发布依据 |
| [项目说明](docs/submission.md) / [参赛准备状态](docs/registration-status.md) | 项目现状、准备材料与待核实事项 |

本仓库介绍的是项目本身；参赛准备状态单独记录，准备材料不代表已经提交报名或通过审核。[原始实施计划](docs/implementation-plan-20261023.md)作为历史保留，未来计划不代表当前能力。
