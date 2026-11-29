# MoonDiscover 项目说明

**申报状态（2026-11-26）**　11 月黑客松报名已通过初审（参赛者确认），当前准备终验。以下对照申报书的「核心功能及边界」和「测试与完成标准」，证据指向可公开复核的仓库内容。

十一月赛验收以 **11 月 30 日 23:59** 的 GitHub 仓库快照为准。初审已通过的参赛者按官方通知持续更新公开仓库即可。开发和 CI 使用 `moonc v1.0.0-rc1+3c0520448`，安装、运行与示例入口见 [README](../README.md#安装与构建)。[工具链配置](../toolchain.json) · [检查、构建和测试流程](../.github/workflows/ci.yml)

## 初审功能与交付证据

| 申报功能 | 可复核的实现与证据 |
| --- | --- |
| DNS 报文处理 | [Wire 实现](../src/wire)与[协议条款对照](rfc-conformance.md)。覆盖名称压缩、二进制 TXT 和受限 NSEC。 |
| 按类型浏览与子类型 | [Avahi 子类型专项](specialized-interop.md)，包含实际组播与子类型过滤。 |
| 实例解析 | [解析契约](dnssd-resolution-contract.md)，按 SRV、TXT 和地址判断完整状态。 |
| SRV 候选管理 | [SRV 选择契约](srv-selection.md)，含优先级、固定种子权重和跨包汇集。 |
| TTL、goodbye、cache-flush 和容量 | [缓存语义](cache-semantics.md)和[缓存回归](../src/cache)。 |
| 受限 NSEC、负缓存与到期恢复 | [NSEC 契约及回归](negative-response.md)和[0.3.0 验收](release-acceptance-0.3.0.md)。 |
| 查询调度和 Known-Answer | [TC 互通及丢包实验](tc-interop.md)，记录定向丢包、自动重发及未恢复轮次。 |
| 生命周期与版本化视图 | [行为契约](behavior-contract.md)与[事件示例](../examples/watch_events)。 |
| Native 网络与 CLI | [README 的构建和命令](../README.md#安装与构建)与[安全模型](security-model.md)。 |
| 录制与离线回放 | [离线演示](../examples/browser_replay)与[回放资源预算](replay-isolation.md)。 |

**验收版本与边界。** `0.3.0` 对应指定 IPv4 接口的 QM 查询端。IPv6 组播、发布者、DNSSEC/NSEC3、通用单播 DNS、跨子网和接口自动迁移不在交付范围。macOS Native Browser 与 Windows 安装版 Bonjour、第二台物理设备、6 小时、多主机实网压力、多个小时级周期的句柄趋势及未完成的组合故障场景仍待验证。详见[支持范围](SCOPE.md)。

同机稳定性复核已经区分 Browser 随打开出现的 `File` 句柄与进程中保留的工作线程类对象。1 小时复跑的严格进程总数断言仍有偏差，50 轮短周期的后半程计数稳定，详见[实测](release-acceptance-0.3.0.md#2026-11-26-windows-句柄复核)。

以下保留历史证据。新增贡献起点见[十一月基线](november-baseline.md)。

终验交付包为 [GitHub v0.3.0](https://github.com/mik1e80/MoonDiscover/releases/tag/v0.3.0) / [Mooncakes 0.3.0](https://mooncakes.io/docs/mik1e80/dnssd)。独立项目安装实验确认 NSEC 负缓存到期后恢复 AAAA 查询，详见[发布与注册表验收](release-acceptance-0.3.0.md#2026-11-26-发布与注册表独立验收)。

仓库：[mik1e80/MoonDiscover](https://github.com/mik1e80/MoonDiscover)，模块 `mik1e80/dnssd`，Apache-2.0。项目方向为原创 MoonBit 局域网服务发现基础组件。

## 解决的问题

局域网服务的端口和地址会变化。应用可以通过 `_http._tcp.local.` 等 DNS-SD 类型发现实例，再拿到 SRV、TXT 与地址，跟踪属性变化、goodbye 和缓存到期，而不把端点写死在代码里。

MoonDiscover 用 MoonBit 实现发现所需的报文、缓存、查询与状态引擎。Native 层提供指定 IPv4 接口的真实组播收发，纯核心可在没有局域网和系统 socket 的环境中回放相同输入。

## 三个完整使用场景

| 场景 | 调用方输入与动作 | 实际输出与验证入口 |
| --- | --- | --- |
| 本地开发 HTTP 服务连接 | 应用知道 `_http._tcp.local.` 和受控 demo token，主动发现服务并请求约定路径 | 得到目标、地址、动态端口与 TXT；`examples/http_connect` 使用发现结果请求 `/moondiscover-demo` 并验证 body，实网报告保存请求记录 |
| 桌面伴随程序持续连接 | Native `Browser.browse` 订阅应用约定的服务类型，按事件维护连接候选；取消时释放浏览器 | 首次解析、TXT 更新、goodbye 移除以及取消后 socket 重开已有受控实网证据；`examples/watch_events` 展示公开 API 持续事件 |
| 局域网服务盘点与离线排查 | CLI 浏览一个或多个指定类型并 `--record`，随后 CLI 或浏览器加载 JSONL | 输出范围、实例、端点、二进制 TXT、完整性和变化原因；固定时间与种子回放可重现该次服务事件，公开 fixture 可离线复核 |

第三个场景只盘点调用方明确订阅的类型，不代表自动枚举所有服务。第二设备互通尚未验证，以上实网范围均为同机独立进程。

## 可检查的成果

- 原始标签字节与二进制 TXT，保留实例内点、flag/empty、重复键语义。
- 范围隔离的 TTL 缓存、goodbye/cache-flush 宽限、部分与完整服务、连续生命周期事件。
- QM 查询抖动、退避、TTL 刷新、Known-Answer、指定实例解析超时与取消；多包扩展按 main 的边界单独列出。
- Native Browser、四个 CLI 命令、实时 JSONL、原始报文录制和固定种子确定性回放。
- 使用发现端点的 HTTP 示例，未通过 Python 发现库代替 MoonBit 内部逻辑。
- 按实际功能与修复逐步提交的 Git 历史、固定版本工具链和轻量 CI。
- main 新增子类型浏览与有界多包 Known-Answer，已分别验证成员筛选、身份复用、TC/问题位置/答案完整性与中途取消；Linux UDP/独立测试解析器与 Avahi 子类型专项已通过，见 specialized-interop.md。
- main 新增 SRV 优先级与固定种子权重候选顺序、公开候选快照、受支持 DTO 记录的原子校验、恶意报文/共享主机生命周期回归，以及 Native 稳定传输错误分类和失败关闭行为。
- CI 明确执行类型检查、格式检查和生成接口无差异检查；改进版本为 0.2.0，发布执行记录见 release-0.2.0.md。

## 演示与证据

从 [README](../README.md) 构建 CLI 后，可用 `replay --file fixtures/live-20261024.jsonl` 离线查看筛选后的真实录制。该样本来自 Windows 上的独立 python-zeroconf 发布进程，服务与 HTTP 端点由测试脚本创建。

[Windows 报告](evidence/windows-live-20261024.json)记录了 8 项通过检查：主动发现、动态端口 HTTP 请求、TXT 更新、goodbye 移除、所有受控进程成功退出、异步取消关闭、录制回放确定性、实网与回放服务事件一致。报告包含源提交、工作树状态、二进制散列和事件时间线。复现脚本为 `tests/interop/live_smoke.py`，轻量测试和来源说明见 [验证文档](verification.md)。

## 支持范围与后续工作

Windows 证据来自同机独立 zeroconf 进程。main 另有[同 Linux VM 的 Avahi 0.8 实网报告](evidence/linux-avahi-20261028.json)，发现、HTTP、更新、goodbye、取消与回放共八项通过；它不回填为已发布 0.1.0 包的 Linux 验证。尚无第二设备、Bonjour 或长时间实网运行证据。多包 Known-Answer 已通过实际 UDP 与独立测试解析器校验，子类型已通过 Avahi 独立发布者验证，范围见 specialized-interop.md。

实时传输仍为 IPv4 QM 组播，单播接收排除。未实现发布者、IPv6 组播、NSEC 负缓存与自动接口切换。main 的容量、异常 PTR、防御性 DTO 校验与跨响应包 SRV 候选选择均有回归；具体契约和限制见 [SCOPE.md](SCOPE.md) 与 [SRV 选择说明](srv-selection.md)。

Mooncakes 0.1.0 已实际发布，[源码标签](https://github.com/mik1e80/moonbit-mDNS-DNS-SD-/tree/v0.1.0)对应 `2b922d6`。无 `moon.work` 源码映射的新工程已从注册表安装、运行公开核心 API、编译 Native 并打开/关闭 socket；归档散列及全部 116 个安装文件匹配。详见[发布记录](evidence/release-0.1.0-20261024.json)和[消费记录](evidence/consumer-registry-20261024.json)。

## 11 月参赛准备说明

`0.2.0` 已在本期完成 Mooncakes 与 GitHub Release 发布，源码为 `aaf6ced`；注册表新工程的核心/新增 API、Native 与归档核对均通过。详见[发布说明](release-0.2.0.md)。[一分钟离线演示](demo/README.md)保留实际录制时的候选版本状态。

已发布的 `0.1.0` 是既有项目基线。main 在 2026-11-01 形成的新增工作包括 SRV 候选选择与快照、记录接纳边界校验、协议状态回归、Native 错误/关闭语义和更明确的 CI 检查。它们与原有功能分开记录，不将旧版本工作重复写成新成果。Known-Answer 多包已有独立解析器核心验收，Linux UDP/独立测试解析器与 Avahi 子类型专项已通过，见 specialized-interop.md；50/200/500 个合成服务已有三轮本机观察，不代表更大规模或长期压力。具体报名入口、规则和提交范围须等官方 11 月公告确认；本说明本身不是报名提交。
