# 变更记录

## 未发布

- 开发分支将 `moonbitlang/async` 更新至 0.22.6，消除 Windows Native 构建中依赖重复定义 `EINVAL` 的警告。

## 0.3.0 — 2026-11-26

- 部分支持 RFC 6762 §7.3，同一 scope 的单问题 IN QM 和已知答案子集可短暂推迟普通查询。隔离刷新与查询输入缓存，排除 Native 自己的组播查询回环。

2026-11-20 维护：减少 NSEC 矛盾检查的缓存扫描，保持 scope 隔离、原子接纳及正向优先。新增真实时间到期恢复、Avahi 两条 PTR 的 Known-Answer 对照和外部项目 NSEC API 检查。补齐协议差异、使用手册、维护路线与候选发布验证。

- 按 RFC 6763 §6.1 将明确否定的 TXT 解释为空属性，并统一零长度与单空字符串的属性语义。负证据到期时重新计算快照，未知 TXT 仍继续查询。

- 按报名驳回意见将受限 mDNS NSEC 纳入必要查询端目标，增加 Type 47 位图解码/编码、畸形 NSEC 单条忽略和不同 next-name 兼容。
- 独立有界负证据缓存、正向优先、类型/名称/IN/scope 隔离；负 TTL 到期恢复查询，不整体否定共享 PTR；公开 Engine/Browser.is_negative。
- 新增负响应、容量原子性、Additional、cache-flush 救回、Replay 和独立 zeroconf 抓包回归，扩充 NSEC fuzz 语料；Avahi 实际 UDP 专项入口。
- README 明确对象、协议角色、必要功能、完整性与认证边界和 Apache-2.0/依赖/RFC 引用责任。发布验证见 [0.3.0 验收记录](docs/release-acceptance-0.3.0.md)。

## 0.3.0 中的 0.2.1-dev 阶段改进（2026-11-05）

2026-11-06 的第四轮加固：

- 实时全局/来源/核心解码前令牌桶和计数；默认 256/64 包每秒，可显式关闭。离线 Replay 保留总量预算，避免误用实时速率破坏回放。
- 按 RFC 6762 接收时忽略 ID/TC/AA 等字段，增加 Section、跨区去重、原子拒绝和无关记录不制造服务的回归。
- 受限查询每秒轮换；事件信封/快照水位用于异步恢复；Native 单驱动检测和网络变化主动关闭。
- 关联记录来源观察与显式广告端点筛选；明确 AAAA-only 完整状态与默认 IPv4 候选为空的区别。
- Wire/Cache/Engine 三类变异、最小化失败样本工具、有限覆盖率观察、TXT 跨包与 SRV 分布区间回归。
- Windows/Linux 生产接收函数的单播 TTL 实收、6 个初始化及 2 个 I/O 故障、独立进程墙钟/CPU/内存预算；2 秒双 Browser 冒烟和 1h/6h 可选观测入口。

最新行为、证据和未验证项见[第四轮记录](docs/security-review-20261106.md)。

- Native 新增 IngressPolicy、SourceNetwork：可选 CIDR 来源范围及严格接收 TTL=255；Datagram/录制暴露可选 IP TTL，默认保留叠加子网兼容行为。
- Browser scope 增加接口地址和独立随机代次，防止固定 seed/同毫秒重开复用身份；录制配置保留来源策略。
- Replay 库累计限制帧数、UTF-8 输入、解码报文、输出条数与字节；预算耗尽清理并关闭，超长 hex 在解码前拒绝。CLI 有界读取同一文件句柄，限制首帧解析深度与重复键。
- 新增 redact 脱敏事件摘要及错误文本屏蔽；摘要不能回放。HTTP 实验只允许连接选定的本机 IPv4，TXT token 仍只是选择条件。
- 新增 Native 有界 fuzz 与失败样本留存、组合资源退化回归，两平台策略测试和 Linux 实际入站来源/TTL/缓存/录制专项。
- 增加安全模型、行为与解析契约、RFC 条款对照；修正旧文档中 SRV 跨包、0.2.0 发布和 RFC 8553 的描述。

本节改进随 0.3.0 交付。当前边界与验证见 [SCOPE](docs/SCOPE.md) 和[本轮记录](docs/security-review-20261105.md)。

## 0.2.0 — 2026-11-01

- 子类型 PTR 浏览；实例和服务类型保留基础身份，与基础类型订阅共享生命周期。
- 有界多包 Known-Answer：问题仅在首包，TC 连续标志，支持取消中途仍待发送的分包；上限 64 包。
- Known-Answer 数量上限按包预算计算为 `max_packets * 256 - 1`，默认 16383 条；字节上限可能进一步限制容量。编码失败时合法问题退化为普通 QM，显式诊断；无效问题单独诊断，不阻塞后续查询。
- Replay 同一帧返回查询编码时产生的诊断，避免最后一帧的错误被留在队列中。
- 公开 `Engine.stats()` 逻辑计数与名称规范化键缓存；50/200/500 合成服务各三轮测量，另有十分钟实际时间资源循环。
- SRV 按优先级和固定 seed 加权顺序公开完整候选；跨响应包汇集未过期 RRSet，支持 cache-flush 宽限与分包救回。
- 公开构造记录的 IN 类型/长度/SRV 字段边界原子校验，新增恶意字节、共享主机和生命周期回归。
- Native run 的失败/取消关闭和稳定错误分类；地址在周期检查前消失时，将 I/O 错误分类为 InterfaceUnavailable，保留正常网络故障的系统错误。
- Linux 专项验证实际多包 UDP/独立测试解析器、取消与普通 QM 降级、Avahi 子类型与共享身份、隔离网卡地址删除/恢复；证据见 `docs/specialized-interop.md`。
- 容量受限时保留已公布且仍有有效订阅及记录的服务，新增项只产生容量诊断，不挤掉旧项造成错误 Removed。
- 对 DNS-SD PTR 的异常 cache-flush 位归一化为 false，避免移除同组其他实例或错误停止 PTR 查询。
- 修复 Linux 测试未创建录制目录的问题，保存浏览器 stdout/stderr/退出码、读线程错误及录制状态；扩大实网工作流触发路径。
- Linux 同 VM 与 Avahi 0.8 的八项实网闭环检查通过，详见 `docs/evidence/linux-avahi-20261028.json`。

新版本发布与注册表消费记录见 [0.2.0 发布说明](docs/release-0.2.0.md)。NSEC、IPv6、发布者及自动接口切换等扩展暂缓；同 VM 专项不代表第二设备、Bonjour 或全部响应抑制行为。0.1.0 的标签和归档保持原样，其中不包含本节修复。

## 0.1.0 — 2026-10-24

Mooncakes 已发布；源码标签 `v0.1.0` 对应 `2b922d6`。注册表包独立消费、Native 编译与 socket 打开/关闭通过，详见 [发布记录](docs/evidence/release-0.1.0-20261024.json)。

### 已实现

- 纯 MoonBit 名称/TXT 模型、有限 DNS-SD wire 解码与 QM 查询编码，公开根包 API。
- 带 scope 的有界 TTL 缓存、goodbye/flush 宽限、PTR/SRV/TXT/地址聚合、部分状态与生命周期事件。
- 注入时钟和随机种子的 QM 抖动/退避/刷新、单包 Known-Answer、指定实例 resolve 超时与取消。
- 指定 IPv4 接口的 Native 组播适配、共享 5353 绑定、入站元数据、异步 Browser 和取消释放。
- browse/resolve/doctor/replay CLI、实时 JSONL、保存原始报文/时钟/种子的录制及确定性回放。
- 公开 API 示例、动态发现端口的受控 HTTP 示例、Windows 独立 zeroconf 进程互通证据、固定工具链与轻量 CI。
- 使用同一纯核心的浏览器离线回放示例，支持加载 JSONL、恢复种子和查看事件/待发查询。

### 已修复

- Native CLI 使用异步 stdout 逐行及时输出事件。
- 唯一记录更新按报文到达序号处理，避免同毫秒 TXT 更新产生暂不可用。
- 空闲定时 tick 不再重复重建服务状态，快照仍提供当前剩余 TTL。
- mDNS 名称上限支持 255 字节加根终止字节，并保持可逆文本表示。
- 同一 tick 内不同服务失效时，事件按各自相关记录保留 goodbye/TTL/flush 原因。
- 超长或截断的 UDP 报文被丢弃，浏览器继续处理后续合法响应；真实 socket 故障继续报错。

### 当前限制

实时传输为 IPv4 QM 组播，单播排除；Linux 仅编译，无第二设备证据。没有发布者、IPv6 组播、子类型、NSEC 负缓存、多包 Known-Answer 或完整 SRV 优先级/权重选择。
