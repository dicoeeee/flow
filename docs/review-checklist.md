# Flow — 交付契约、验收标准与审查门禁

本清单既是 **Codex 交付前的强制自查门禁**，也是 **审阅者逐项审查的统一标准**。每一项均为二元判定（通过 / 未通过）。

---

## 一、要求 Codex 提交的交付件（4 大类，缺一不进审查）

1. **Swift Package 源码工程**：`Package.swift`、`Sources/FlowCore/`（含 `TimelineDomain`、`DailyTimelineStore`、`TimelineReviewStore`）与 `Sources/Flow/`（含 `DailyTimelineView`、`TimelineEntryEditor`、`TimelineAllocationBar` + 上轮 4 项精修），严格遵循 `docs/architecture.md` 的 4 层依赖红线，单源码文件不超过 ~260 行。
2. **5 组单元测试套件**：`Tests/FlowCoreTests/` 下的 `TimerEngineTests.swift`、`FlowStoreTests.swift`、`TimelineTests.swift`、`RemindersAndSettingsTests.swift`、`CapsulePlacementTests.swift`。
3. **打包脚本与唯一可运行成品**：`scripts/build-app.sh` 嵌入 `Resources/AppIcon.icns`，产出并仅保留唯一应用包 **`build/Flow.app`**（`build/` 下不得残留其他 `.app` 或 XCTest 宿主包）。
4. **完整验证证据包（位于 `build/verification/`）**：
   - `验收报告.md`：必须包含 ① 改前/改后 `build/Flow.app` SHA-256 与性能前后对照表 ② 6 项 L1 原始命令结果索引 ③ `01`–`10` 真机截图索引 ④ 下文 A1–A10 / B1–B8 / C1–C8 / D1–D5 逐项二元自查表 ⑤ 清晰的 L3 人工桌面签收步骤；
   - `L1-commands.txt` + `raw/cpu-idle.log` + `raw/cpu-overtime.log` + `raw/timeline-export.md`；
   - **L2 10 张真机截图（`01`–`10` PNG）**。

### L1 必交自动化与静态证据（6 项原始命令输出）

1. **测试与严格并发**：`swift test` 完整输出 + 全新目录严格并发及 `-Xswiftc -warnings-as-errors` 从零编译运行，5 组全绿、0 warning。
2. **Release 构建与打包**：`swift build -c release` 与 `./scripts/build-app.sh` 完整输出。
3. **红线、体量与发布纯净度扫描**：
   - `Sources/FlowCore/` 零 `import AppKit / SwiftUI / EventKit / AVFoundation`；
   - `Sources/Flow/Views/` 零直连 `TimerEngine / SettingsStore / DailyTimelineStore / EKEventStore / EventKit`；
   - `Sources/Flow/Adapters/` 零反向引用 `Views / App / SwiftUI`；
   - 全文零 EventKit `.save(` / `.remove(`、零 `shadow(radius:` 动画、零 `@unchecked Sendable` / `nonisolated(unsafe)`；
   - Release 二进制零 Debug 预览样本标记泄露，且附 `wc -l` 全部源码行数表。
4. **图标、Info.plist、签名与唯一包校验**：
   - `plutil -lint build/Flow.app/Contents/Info.plist` 输出 `OK`；
   - `defaults read "$(pwd)/build/Flow.app/Contents/Info" CFBundleIconFile` 输出 `AppIcon` 且 `cmp -s Resources/AppIcon.icns build/Flow.app/Contents/Resources/AppIcon.icns` 字节一致；
   - `codesign --verify --deep --strict -v build/Flow.app` 通过；
   - `find build -maxdepth 3 -name '*.app'` 仅命中 `build/Flow.app`（确认 XCTest 临时宿主已从临时 `.noindex` 目录注销并移除）。
5. **独立启动 Release `build/Flow.app` 性能前后对照**（非 XCTest 宿主，且按 `AGENTS.md` 第 5 条保留改前对比基准与 SHA-256）：
   - `idle` 静置 60 秒平均 CPU `< 1%`（`raw/cpu-idle.log`）；
   - **`flowOvertime` 呼吸光晕运行 60 秒平均 CPU 实测回报**（目标较此前 ~15.5% 显著优化至 `< 3%`，`raw/cpu-overtime.log`），并提供证据确认 `BreathingHalo.updateNSView` 不再每秒触发、悬停收起延迟至动画结束后再缩窗。
6. **真实 Markdown 总结导出样本**：将实际由 `copyableMarkdown()` 生成的当日总结保存至 `build/verification/raw/timeline-export.md`，覆盖当日总览、并行事项分布与时间线明细。

### L2 必交真机截图证明（10 张，存至 `build/verification/`）

- `01-main-panel-idle-light.png`：浅色模式主面板待机态（**核验弹窗顶部箭头与面板材质色差断层已消除**、底部可见 `时间线 ›`）。
- `02-main-panel-idle-dark.png`：深色模式主面板（展开「自定义」分钟调节器，核验无色差断层与清晰对比度）。
- `03-capsule-focusing-silent.png`：专注中置顶迷你胶囊静默态（叠加在其他窗口之上，展示 **2–3 项多任务简写 `<首项> 等 N 项`**，零按钮，右上角安全留白）。
- `04-capsule-focusing-hover.png`：专注中胶囊悬停展开态（按屏幕象限向内侧展开、无越界裁切）。
- `05-capsule-confirm-end.png`：未达标专注点击「结束」后的就地 `结束?` 确认芯片。
- `06-capsule-overtime-and-panel.png`：心流延展态（`+MM:SS` 琥珀金呼吸微光胶囊 + 主面板「本次休息」调时、活动态 `+ 添加事项` 与底部已入账今日汇总）。
- `07-capsule-breaking-and-completed.png`：休息中（鼠尾草绿倒计时）与休息结束态（常显「下一轮 / 关闭」胶囊）。
- `08-reminders-long-list.png`（`#if DEBUG`）：50 条高优先级限高滚动列表，展示 **2–3 项多选高亮环**（无复选框）与上限轻提示。
- `09-daily-timeline-overview.png`：每日时间线回顾总览（顶栏 `‹ 返回` / `‹ 今天 ›` / 复制按钮、顶部 `4pt` 事项占比色条、完整呈现 `达标专注(+Xm)` + `≥5 分钟片段` + `≥15 分钟空闲间隙(+ 补充)` + `手动补充` + `自由专注`）。
- `10-timeline-split-and-gap-edit.png`：组合图，清晰展示（a）展开 2–3 项并行记录后的**可拖拽分段比例条 + 快捷分配芯片（`均分 / 7:3 / 8:2`）** 调整后状态，以及（b）空白间隙 `+ 补充` 预填起止时间的就地输入条与 `已复制` 反馈状态。

*(说明：遇 macOS 录屏权限受阻须如实回报阻塞点，严禁跳过或伪造截图；`#if DEBUG` 样本开关绝不得编入 Release 二进制。)*

### L3 人工真机手感与听感终验清单

- 全屏编辑器持续打字 + 到点操作/拖拽胶囊直接续打不丢焦点、透明圆角及外侧首次点击与滚轮穿透（B6）；
- 主面板时间线点击间隙 `+ 补充` 与自由专注补名时的真实**中文拼音输入法**键入顺畅度，关闭弹窗后无焦点残留；
- 动效 120Hz 丝滑度（悬停收起无首帧截断、入场/拖拽无窗口边界裁切、多任务比例条分界点 1:1 跟手、`NSPopover` 原生开关过渡与系统 Reduce Motion 实测）（C1–C8）；
- 专注钵声与休息双音听感（A8）及物理断外屏回弹（B1）。

---

## 二、判定分级（P0 一票否决 vs P1 体验打磨）

- **P0 一票否决（任一不通过即打回修改，不予验收）**：
  - 存在任何修改/完成/删除系统提醒事项的写操作，或展示非高优先级（非 `1...4`）/已完成事项；
  - 胶囊抢占前台焦点、激活应用、弹模态框，或透明区拦截下层点击/滚轮；
  - Mac 睡眠时间被计入专注或心流延展；
  - 专注达标记录丢失、退出未结算、重复入账、未达标存在绕过二次确认的「去休息」路径，或真实专注/`≥5 分钟` 片段可被删除；
  - 多任务时间分配之和与真实总时长不一致（出现时间膨胀或丢秒）；
  - `swift test` 存在失败或 Swift 6 严格并发/编译警告；
  - 违反 `docs/architecture.md` 任意一条依赖红线或出现明显上帝文件（> ~260 行）；
  - `build/Flow.app` 无法启动、出现 Dock 图标、缺失或未签名嵌入 `AppIcon.icns`、缺少「退出 Flow」入口，或 `build/` 残留多余 `.app` 包；
  - 独立 Release `flowOvertime` CPU 未实测或未从 ~15.5% 有效下降；
  - 缺失上述 6 项 L1 输出、`raw/timeline-export.md` 或 `01`–`10` 任一核心截图（且未声明环境权限阻塞）。
- **P1 体验打磨（允许首轮指出后微调迭代）**：
  - 动画弹簧阻尼与节奏微调、提示语音色/音量精细打磨、深浅色局部间距与对比度精修。

---

## 三、逐项验收清单

### A. 核心功能与状态机

- [ ] **A1. 预设、自定义可逆展开与达标后休息调时** `[L1+L2]`：待机支持 `25/5`、`45/10`、`60/15` 与自定义（1–180 / 1–60）并持久化；**点开「自定义」未改动数值再点收起时保持原预设选中态不变**；达标进入 `flowOvertime` 后支持一键默认休息与主面板微调 `本次休息`。
- [ ] **A2. 开始专注自动切胶囊** `[L2]`：点击「开始专注」后主面板自动收起，屏幕平滑出现置顶迷你胶囊。
- [ ] **A3. 心流延展与清醒计时** `[L1+L2]`：专注到达 `00:00` 播放轻柔提示音、亮起呼吸微光并自动转 `+00:01...` 正计时；专注与延展严格剔除 Mac 睡眠时间，休息按真实自然经过时间结束。
- [ ] **A4. 休息与下一轮有效任务闭环** `[L1+L2]`：休息结束播放轻柔提示音进入 `breakCompleted`，常显「下一轮 / 关闭」；点「下一轮」逐项校验原绑定高优先级提醒有效性并自动剔除已失效项与临时手动标签。
- [ ] **A5. 严格只读高优先级提醒事项** `[L1+L2]`：代码全文不含任何 EventKit 写操作；仅展示未完成且优先级 `1...4` 的条目；权限引导与 `Info.plist` 诚实说明系统完整访问权限与 Flow 只读行为。
- [ ] **A6. 提醒事项权限与空态完整** `[L2]`：未授权、已拒绝（直达系统隐私页）、空态三态清晰可用，且系统变更或重开面板时自动静默刷新。
- [ ] **A7. 今日统计即时落盘、退出结算与跨日归属** `[L1+L2]`：由 `DailyTimelineStore` 单源派生；专注达标瞬间即落盘 `.completedFocus`（`次数 +1` 与计划时长）；「去休息 / 完成 / 正常退出」按 `sessionID` 幂等补结延展秒数，整轮归属达标当天；跨自然日自动切新日计数。
- [ ] **A8. 轻柔提示音与静音** `[L1+L3]`：纯本地合成柔和提示音无刺耳感，静音开关持久化并即时生效。
- [ ] **A9. 每日时间线、空白补录、≥5 分钟片段与一键复制** `[L1+L2+L3]`：主面板底部一键进入每日回顾并支持 `‹ 今天 ›` 翻看历史日；自动识别 `≥ 15 分钟` 空白间隙并预填起止时间就地补录，底部支持补充任意时段；中途结束清醒 `≥ 5 分钟` 记为 `片段` 参与时间分布但不计入完成次数（`< 5 分钟` 忽略）；无绑定专注显示 `自由专注` 且支持就地补名；仅手动补录可二次确认 `删除?`；一键复制干净 Markdown 总结（附 `raw/timeline-export.md`）。
- [ ] **A10. AI 并行多任务（1–3 项）与默认均分 + 轻量快分** `[L1+L2+L3]`：待机列表支持多选 1–3 项高优先级提醒（满 3 项轻提示 `最多同时专注 3 项`），活动态与时间线支持随时增删事项至多 3 项；悬浮胶囊多任务简写为 `<首项> 等 N 项`；多事项时间默认按最大余额法严格均分（总和 100% 等于真实时长），展开条目后支持直接拖拽分段比例条或一键点选 `均分` / `7:3` / `8:2` / `5:3:2` 快速调整。

### B. 「复杂留给系统」8 项 UX 原则审查

- [ ] **B1. 系统能判断的不留给用户** `[L1+L2]`：安全落位、多屏回弹、提醒自动刷新、睡眠剔除、失效任务清理、`≥ 15 分钟` 间隙自动预填起止时间、多任务默认均分防膨胀、跨零点归零均自动完成。
- [ ] **B2. 此刻没用的就不出现** `[L2]`：自定义区默认折叠；未达标专注不显示「去休息」；胶囊静默态零按钮（`breakCompleted` 例外）；时间线与多任务比例条按需展露；`< 5 分钟` 取消碎片与 `< 15 分钟` 正常休息间隙静默过滤。
- [ ] **B3. 能替人做的就直接做** `[L1+L2]`：自动切胶囊、达标即落盘与转延展、退出自动结算、休息完一键下一轮、点间隙 `+ 补充` 自动填时间聚焦输入、一键复制总结、被拒直达隐私页、贴边 14pt 吸附。
- [ ] **B4. 同一件事处处一样** `[L2]`：菜单栏、主面板、悬浮胶囊、每日时间线统一语义色、等宽数字与权威中文文案表。
- [ ] **B5. 按下去有回应，再按能收回** `[L2+L3]`：按下即时反馈；提醒行点选/取消；自定义仅查看再点收起不改预设；静音、暂停/继续、自由专注改名、比例条点 `均分` 复位均完全可逆。
- [ ] **B6. 不打断人手上的事（真机必验场景）** `[L2+L3]`：全屏编辑器持续打字 + 到点后操作/拖拽胶囊直接续打仍落入原编辑器；胶囊旁透明圆角及外侧点击与滚轮首次直达下层编辑器；悬停按左右象限内侧展开不逃离光标；时间线输入框仅在主面板主动点击时接收中文输入，与胶囊彻底隔离。
- [ ] **B7. 常用的好做，会丢东西的难误碰** `[L1+L2]`：未达标专注仅「结束」一条路径且就地 `结束?` 二次确认；时间线仅手动补录允许 `删除?` 二次确认，真实专注与片段不可误删。
- [ ] **B8. 界面自己说明自己** `[L2]`：微色点+高亮环传达只读绑定；实心/虚线/中性节点区分达标/片段/补充；分段比例条所见即所得，无教程弹窗与术语泄露。

### C. 苹果级动效与无障碍审查

- [ ] **C1. 统一动效语言** `[L1]`：全项目所有动效均引用 `FlowMotion` 令牌，无散落硬编码魔法时长与不协调曲线。
- [ ] **C2. 数字物理方向与微环补间** `[L1+L3]`：倒计时下滚、延展上滚、分配分钟滚动，全程 `.monospacedDigit()` 零横向抖动；`ProgressRing` 同步对 `progress` 平滑插值。
- [ ] **C3. 胶囊入退场、无裁切与可打断性** `[L1+L3]`：窗口预留紧凑纯透明边距，入场 `offset(y: -6)` 与拖拽 `scaleEffect(1.02)` 零裁切；退场途中重启立即无缝接回。
- [ ] **C4. 悬停防抖、稳固锚定与延迟缩窗** `[L2+L3]`：移入零延迟、移出 ~120ms 防抖；左右象限锚定稳固；**悬停收起等待 `FlowMotion.morph` 动画结束后再缩小 `panel.frame`**（中途移回可打断），无首帧硬切按钮。
- [ ] **C5. 拖拽跟手、吸附可打断与比例条跟手** `[L1+L3]`：胶囊拖拽 1:1 跟手、吸附中途再抓立刻打断；多任务比例条分界点拖拽 1:1 跟手且平滑吸附。
- [ ] **C6. 连续性与原生弹窗过渡** `[L1+L3]`：预设滑块 `matchedGeometryEffect`、图标 `.symbolEffect(.replace)`（含复制对勾）、就地 `结束?`/`删除?` 变形、主面板↔时间线与日期翻页方向连贯、`NSPopover` 按系统 Reduce Motion 恢复原生开关过渡。
- [ ] **C7. Reduce Motion 逐项移除位移/缩放** `[L1+L3]`：开启 macOS「减少动态效果」后，自定义区、时间线切换、日期翻页、间隙补录与比例区展开均仅 `.opacity`（无 `.move`/`.offset`），胶囊入退场与悬停无 `scale`/`offset`，拖拽无抬升缩放，按钮无 `0.96` 缩放，数字无滚动，呼吸光晕为静态暖环，`popover.animates = false`。
- [ ] **C8. 深浅色、箭头与多布局** `[L2]` 在白色窗口上分别用浅色和深色外观打开弹窗。核验首次点击前后及切换时间线时箭头与正文底色一致，计时、辅助小字和按钮清晰可读。窄屏、宽屏、超长任务名和时间线长列表均无溢出。

### D. 架构耦合、工程质量、性能与打包验收

- [ ] **D1. 单元测试全绿** `[L1]`：`swift test` 及严格并发构建全部通过且零警告，完整覆盖 `docs/architecture.md` 第 5 节的 **5 组测试**（含 `TimelineTests`）。
- [ ] **D2. 分层与依赖红线（静态核查）** `[L1]`：
  - `Sources/FlowCore/` 零 `import AppKit / SwiftUI / EventKit / AVFoundation`；
  - `FlowStore` / `TimelineReviewStore` 不持有 150ms 加载防闪烁延时逻辑或命令式关闭弹窗回调；
  - `Sources/Flow/Views/` 仅依赖 `FlowStore` / `TimelineReviewStore` 与 `Design/`；
  - `Sources/Flow/Adapters/` 不反向依赖 `Views/` 或 `App/`；
  - 几何运算全委托 `CapsulePlacement`，时间线间隙/分配/聚合/Markdown 全委托 `TimelineDomain`；
  - 单文件体量均衡（约 50–240 行，不超过 ~260 行），无上帝文件或薄转发壳。
- [ ] **D3. Swift 6 并发干净** `[L1]`：严格并发检查下零 data race 警告，零 `@unchecked Sendable` / `nonisolated(unsafe)`。
- [ ] **D4. 性能可复核实测（独立 Release `build/Flow.app`）** `[L1+L3]`：
  - `FloatingCapsuleView` 秒数下沉至叶子视图，不每秒触发 `BreathingHalo.updateNSView`；`MenuBarController` 缓存状态栏图标不每秒重建 `NSImage`；
  - **独立启动 Release `build/Flow.app`** `idle` 静置 60 秒平均 CPU `< 1%`；
  - **独立启动 Release `build/Flow.app`** `flowOvertime` 呼吸光晕运行 60 秒平均 CPU 实测回报（较此前 ~15.5% 显著优化至 `< 3%`），且源码确认零 `shadow(radius:` 动画；
  - 50 条高优先级提醒列表与全天多条时间线滚动流畅无明显卡顿。
- [ ] **D5. 原生打包、正式图标与唯一包验收** `[L1+L2]`：`./scripts/build-app.sh` 在唯一路径 `build/Flow.app` 成功打包并签名，内含与 `Resources/AppIcon.icns` 字节一致的 `Contents/Resources/AppIcon.icns`，`Info.plist` 声明 `CFBundleIconFile = AppIcon`、`LSUIElement = true` 及诚实透明的 Reminders 权限文案；`build/` 无多余 `.app`；双击启动无 Dock 图标、菜单栏常驻且支持「退出 Flow」。
