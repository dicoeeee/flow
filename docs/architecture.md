# Flow — 技术架构与模块化实现方案

## 1. 技术栈与运行环境

- **语言与框架**：Swift 6（严格并发安全）、SwiftUI、AppKit（`NSStatusItem` / `NSPopover` / `NSPanel`）、EventKit、AVFoundation。
- **最低系统版本**：macOS 14.0+（本机环境已确认：Apple Silicon `arm64`，Xcode 26.5，Swift 6.3）。
- **构建与图标资产**：Swift Package（`Package.swift`）管理双目标代码与单元测试 + `Resources/AppIcon.icns`（已生成的全分辨率 10 档 macOS 正式图标）+ `scripts/build-app.sh` 输出唯一保留的可双击运行成品 `build/Flow.app`。

---

## 2. 四层低耦合架构与依赖方向

全项目采用严格单向依赖的 4 层架构：通过 `L2 Application` 的主门面 `FlowStore` 及其同层子门面 `TimelineReviewStore`（由 `FlowStore` 暴露 `store.timeline`，两者共享同一份 `DailyTimelineStore`）收口全部领域与状态编排——既让视图层保持单一入口，又把 `1 Hz` 实时计时刷新与历史时间线浏览彻底隔断；所有纯状态机、提醒筛选、时间线/多任务分配与悬浮窗几何运算全部下沉至零平台框架依赖的 `FlowCore`；仅在真正存在「生产 + 单测」双实现的边界设立接缝（`ClockReading` 提供器、`RemindersSource`、`ChimePlaying`）；纯 UI 反馈细节（如 150ms 加载延迟显示、弹窗开关与输入框 key-window 焦点时机）保留在表现层与窗口壳层。

```mermaid
flowchart TD
    subgraph Flow["Flow (macOS App Target)"]
        App["L4 App 窗口壳层\nFlowApp / MenuBarController\nFloatingCapsuleController / FloatingCapsulePanel"]
        Views["L4 Views 声明式视图层\nMainPanelView / DurationPickerView / RemindersSectionView\nDailyTimelineView / TimelineEntryEditor / TimelineAllocationBar\nFloatingCapsuleView"]
        Design["L4 Design 视觉与动效层\nFlowTheme (FlowMotion) / BreathingHalo / FlowControls"]
        Adapters["L3 Adapters 平台适配层\nEventKitRemindersAdapter / GentleChimePlayer"]
    end

    subgraph Core["FlowCore (纯逻辑 Target，仅 Foundation + CoreGraphics)"]
        Store["L2 Application 编排层\nFlowStore (主门面) + TimelineReviewStore (时间线子门面)"]
        Domain["L1 Domain 领域层\nFlowModels / TimerEngine / RemindersDomain\nTimelineDomain / CapsulePlacement"]
        State["L1 State 持久化层\nSettingsStore / DailyTimelineStore"]
    end

    App --> Store
    App --> Views
    App --> Adapters
    Views --> Store
    Views --> Design
    Adapters -.实现接缝.-> Store
    Adapters -.实现接缝.-> Domain
    Store --> Domain
    Store --> State
```

### 依赖红线（静态审查门禁）

1. **`FlowCore` 纯净红线**：严禁 `import AppKit`、`SwiftUI`、`EventKit` 或 `AVFoundation`（仅允许 `Foundation` 与 `CoreGraphics`）；`FlowStore` / `TimelineReviewStore` 不负责 UI 动画防闪烁延时（如 150ms）或命令式窗口关闭回调。
2. **视图单一依赖红线**：`Sources/Flow/Views/` 严禁直接持有或调用 `TimerEngine`、`SettingsStore`、`DailyTimelineStore` 或 `EKEventStore`，只能观察 `FlowStore` / `TimelineReviewStore` 并派发单一语义动作。
3. **适配器无回流红线**：`Sources/Flow/Adapters/` 仅实现 `FlowCore` 接缝协议，严禁反向依赖 `Views/` 或 `App/`。
4. **几何与时间线算法唯一真相红线**：`FloatingCapsuleController` 全部几何运算委托 `CapsulePlacement`；时间线间隙识别、最大余额法多任务时间分配、按事项聚合与 Markdown 总结全部委托 `TimelineDomain`。

---

## 3. 目录布局与模块体量约束

每个源文件聚焦单一职责，单源码文件体量控制在约 **50–240 行**（硬上限 ~260 行；无上帝文件，无 20 行薄转发壳）：

```text
flow/
├── AGENTS.md
├── Package.swift
├── Resources/
│   ├── AppIcon.icns                              # (已生成) 10 档全分辨率 macOS 正式图标（A1 水平海面破晓）
│   └── AppIcon-1024.png                          # (已生成) 1024x1024 透明底母版
├── docs/
│   ├── product-spec.md
│   ├── motion-spec.md
│   ├── architecture.md
│   └── review-checklist.md
├── Sources/
│   ├── FlowCore/                                 # 纯业务逻辑 Target（仅 Foundation + CoreGraphics）
│   │   ├── Domain/
│   │   │   ├── FlowModels.swift                  # (~120行) ClockReading、状态枚举、预设、任务快照、今日统计与格式化
│   │   │   ├── TimerEngine.swift                 # (~170行) 纯值双时钟状态机 struct（sessionID、达标/延展/≥5m片段事件）
│   │   │   ├── RemindersDomain.swift             # (~70行)  ReminderItem、授权态、RemindersSource 接缝、纯过滤排序
│   │   │   ├── TimelineDomain.swift              # (~160行) 时间线条目/间隙/桶模型、最大余额分配、聚合与 Markdown 报告
│   │   │   └── CapsulePlacement.swift            # (~100行) 默认落位、可视区钳制、18pt→14pt 吸附、左右象限锚定
│   │   ├── State/
│   │   │   ├── SettingsStore.swift               # (~70行)  预设/自定义时长(钳制)、静音与胶囊锚点持久化
│   │   │   └── DailyTimelineStore.swift          # (~140行) 单源按日时间线 JSON 持久化（派生 TodayStats + 兼容旧 stats 迁移）
│   │   └── Application/
│   │       ├── FlowStore.swift                   # (~210行) @MainActor @Observable 实时会话与提醒主门面（暴露 timeline 子门面）
│   │       └── TimelineReviewStore.swift         # (~130行) @MainActor @Observable 时间线浏览、翻页、补录、分配与导出子门面
│   └── Flow/                                     # macOS 应用表现与平台适配 Target
│       ├── Adapters/
│       │   ├── EventKitRemindersAdapter.swift    # (~100行) 只读 EKEventStore 实现 RemindersSource + 变更监听
│       │   └── GentleChimePlayer.swift           # (~60行)  纯 Swift 合成 PCM 缓冲实现 ChimePlaying
│       ├── Design/
│       │   ├── FlowTheme.swift                   # (~110行) 深浅色语义色板、字体规范与统一 FlowMotion 令牌
│       │   ├── BreathingHalo.swift               # (~80行)  RenderServer 缓存层透明度呼吸光环
│       │   └── FlowControls.swift                # (~130行) FlowTactileButtonStyle、ProgressRing、ClockDigits、ConfirmChip
│       ├── App/
│       │   ├── FlowApp.swift                     # (~60行)  @main 与极薄 AppDelegate（装配、退出结算、系统通知转发）
│       │   ├── MenuBarController.swift           # (~130行) NSStatusItem 缓存图标、NSPopover 动画与中文输入焦点、右键退出
│       │   ├── FloatingCapsulePanel.swift        # (~90行)  非激活跨全屏 NSPanel 与透明指针追踪
│       │   └── FloatingCapsuleController.swift   # (~160行) 透明边距防裁切、延迟缩窗、直跟手拖拽与可中断吸附
│       └── Views/
│           ├── MainPanelView.swift               # (~170行) 主面板壳（顶栏、专注/时间线切换、计时/调休、活动态加挂、底栏）
│           ├── DurationPickerView.swift          # (~120行) 滑块档位 + 可逆折叠自定义调节（未改数不切自定义态）
│           ├── RemindersSectionView.swift        # (~120行) 高优先级四态视图（1–3 项多选、微色点+高亮环、150ms 反闪烁）
│           ├── DailyTimelineView.swift           # (~170行) 每日时间线壳（顶栏翻页/复制、4pt 占比色条、滚动流水与间隙槽）
│           ├── TimelineEntryEditor.swift         # (~150行) 空白间隙 `+ 补充` 与条目多任务编辑表单（内嵌比例条与删除确认）
│           ├── TimelineAllocationBar.swift       # (~130行) 2–3 项并行可拖拽分段比例条 + 快捷分配芯片（均分/7:3/8:2/5:3:2）
│           └── FloatingCapsuleView.swift         # (~140行) 迷你胶囊 UI（叶子视图隔离每秒计时刷新、象限展开、多任务简写）
├── Tests/
│   └── FlowCoreTests/
│       ├── TimerEngineTests.swift                # 双时钟状态机、暂停保真、睡眠隔离、达标/延展/≥5m片段事件
│       ├── FlowStoreTests.swift                  # 端到端编排：多选(1–3)、达标落盘、退出结算、跨日归属、下一轮多任务校验
│       ├── TimelineTests.swift                   # 时间线间隙(≥15m)、最大余额均分/权重分配、聚合、手动补录/删改、Markdown、旧数据兼容
│       ├── RemindersAndSettingsTests.swift       # 高优先级(1...4)过滤排序、时长钳制与持久化
│       └── CapsulePlacementTests.swift           # 首启右上角、边缘 18pt→14pt 吸附、多屏回弹、左右象限锚定
└── scripts/
    └── build-app.sh                              # Release 编译、拷贝 AppIcon.icns、组装唯一 build/Flow.app 并签名
```

---

## 4. 核心模块设计与工程防坑指南

### 4.1 双时钟纯值状态机（`Domain/FlowModels.swift` & `Domain/TimerEngine.swift`）

- **极简双时钟读数**：`ClockReading(wallDate: Date, awakeTime: TimeInterval)`（生产读 `Date()` + `ProcessInfo.processInfo.systemUptime`）。
- 换日通知可由 Foundation 在后台线程发送。`FlowApp` 将这些时钟事件交给主线程更新 `FlowStore`。主线程收到睡眠通知时立即采样。
- **纯值状态机**：每次开始新一轮专注分配唯一 `sessionID: UUID` 并记录 `sessionStartedAt: Date`，所有动作显式接收 `ClockReading` 并返回确定性领域事件 `[TimerEvent]`：
  - `.focusTargetReached(sessionID: UUID, startedAt: Date, reachedAt: Date, plannedFocusSeconds: Int)`：达标瞬间发出，立即创建 `.completedFocus` 时间线记录并落盘。
  - `.flowOvertimeSettled(sessionID: UUID, deltaSeconds: Int, settledAt: Date, targetDayDate: Date)`：进入休息、完成或退出时仅发出未结算增量秒数（内部追踪 `settledOvertimeSeconds`，绝对幂等）。
  - `.partialFocusEnded(sessionID: UUID, startedAt: Date, endedAt: Date, activeSeconds: Int, plannedSeconds: Int)`：在 `focusing` / `paused(focusing)` 调用 `cancelFocus` 或 `settleForTermination` 且清醒已专注秒数 **`>= 300`** 时发出（幂等不重发）；`< 300` 秒静默丢弃。
  - `.breakFinished`：休息倒计时到达 `00:00` 时发出。
- **状态铁律**：专注/延展仅计 `awakeTime`（剔除 Mac 睡眠）；休息计 `wallDate`；未达标禁止 `startBreak()` 绕过确认。

### 4.2 时间线与 AI 多任务分配领域（`Domain/TimelineDomain.swift`）

纯值类型与确定性纯函数（零 I/O，100% 单测）：

1. **核心模型**：
   - `TimelineTask(id: String, title: String, listColor: ListColor?, reminderID: String?)`（支持来自高优先级提醒或用户手写短标签；空数组表示「自由专注」）。
   - `TimelineEntryKind`: `.completedFocus` / `.partialFocus` / `.manualActivity`。
   - `TimelineEntry`：含 `id`、`dayKey`、`kind`、`startedAt`、`endedAt`、`activeSeconds`、`plannedSeconds`、`overtimeSeconds`、`tasks: [TimelineTask]`、`weights: [Double]?`（`nil` 表示默认均分）。
2. **最大余额法时间分配（`allocateSeconds(total:count:weights:)`）**：
   - 输入任意总秒数 `total`、任务数 `count`（1–3）与可选正权重数组 `weights`（`nil` 时视为等权 `[1, 1, ...]`）。
   - 按 Largest Remainder Method（最大余额法）分配整数秒，**数学保证 `sum(result) == total`**；当延展结算推进总秒数时，同一份 `weights` 自动等比扩展且永不出现 1 秒误差或超 100% 膨胀。
   - 提供预设权重：`SplitPreset`（2 项：`even`、`7:3`、`8:2`；3 项：`even`、`5:3:2`）与拖拽步进吸附函数（总长 `≥ 15m` 吸附至 5 分钟步进，短段吸附至 1 分钟步进，确保每项至少 `≥ 60s` 或短段 `≥ 1s`）。
3. **空白间隙自动检测（`buildTimelineItems(entries:minGapSeconds:)`）**：
   - 按 `startedAt` 升序排列当日条目；若 `next.startedAt - prev.endedAt >= 900`（15 分钟），在两者间插入 `TimelineGap(startedAt: prev.endedAt, endedAt: next.startedAt)`；合并重叠边界时不产生负间隙。
4. **按事项聚合（`aggregateByTask(entries:)`）**：
   - 将每条记录的 `activeSeconds` 按 `allocateSeconds` 分配到其 `tasks`（空任务归入「自由专注」），按标准化标题合并当日投入总秒数、参与段数及是否含并行段，按总秒数降序输出 `TaskTimeBucket`（供顶部 `4pt` 色条与汇总展示）。
5. **干净 Markdown 总结（`markdownReport(dayKey:entries:calendar:)`）**：
   - 生成可直接粘贴至笔记/周报的纯文本 Markdown（标题日期、当日总览、事项分布列表含并行说明、时间线逐条明细含延展与拆分）。

### 4.3 单源时间线持久化（`State/DailyTimelineStore.swift`）

- 取代旧 `TodayStatsStore` 成为唯一事实源，将所有日期的时间线数据以单个紧凑 JSON 文件原子写入 `Application Support/Flow/timeline.json`（构造函数支持注入临时文件 `URL` 与旧 `UserDefaults`，实现 100% 隔离单测）。
- **平滑兼容迁移**：若某日 JSON 中尚无记录而旧 `UserDefaults` 的 `flow.stats.<dayKey>` 存在历史汇总，自动安全保留/兼容读取。
- **派生 `TodayStats`**：直接由当日 `.completedFocus` 条目汇总得出 `count` 与 `focusSeconds`（`.partialFocus` 与 `.manualActivity` 绝不计入 `count`），杜绝两套存储口径漂移。
- **变更通知**：写入后触发轻量 `onChange` 通知同层 `TimelineReviewStore` 与 `FlowStore` 刷新派生状态。
- **删除边界保护**：`deleteManualEntry(id:)` 仅允许删除 `.manualActivity` 条目，对 `.completedFocus` / `.partialFocus` 静默拒绝，防误删真实心流记录。

### 4.4 双协同应用门面（`FlowStore` + `TimelineReviewStore`）

- **`FlowStore`（`@MainActor @Observable`，~210 行）**：聚焦实时专注会话、按需 `1 Hz` 计时、1–3 项高优先级提醒多选与活动态增删、达标落盘/延展结算/片段记录、下一轮逐项有效任务校验、静音与音效调度，并对外暴露只读属性 `public let timeline: TimelineReviewStore`（共享注入的 `DailyTimelineStore` 与 `clock`）。
- **`TimelineReviewStore`（`@MainActor @Observable`，~130 行）**：聚焦每日回顾与编辑——`selectedDayKey`、`canGoForwardDay`、`shiftDay(by:)`、`resetToToday()`、`displayItems`、`taskBuckets`、`totalRecordedSeconds`、`updateEntryTasks(id:tasks:)`、`updateEntryWeights(id:weights:)`、`addManualEntry(startedAt:endedAt:tasks:)`、`deleteManualEntry(id:)`、`copyableMarkdown()`。
- **观测隔离收益**：`DailyTimelineView` 仅观测 `store.timeline`，使实时计时每秒 `store.seconds` 变化完全不触发时间线视图重算。

### 4.5 性能、弹窗与胶囊窗口精修要点（`App/` & `Views/`）

1. **解决 `flowOvertime` 活动态 CPU 偏高问题**：
   - **`FloatingCapsuleView.swift` 叶子视图隔离**：顶层胶囊壳仅观察 `phase`、`sessionTasks`、`interaction` 等低频状态；**将 `store.seconds` 与 `store.progress` 的读取严格下沉至独立子视图（`CapsuleClockLeaf`）**，彻底避免每秒 1 Hz 刷新重建整棵胶囊树、重复触发 `onGeometryChange` 及每秒调用 `BreathingHalo.updateNSView`。
   - **`MenuBarController.swift` 缓存状态栏图标**：按 `(phase, isDarkAppearance)` 缓存 `NSImage`，仅在阶段或外观变化时刷新图标，杜绝每秒重建 `NSImage` 与重排菜单栏。
2. **修复胶囊窗口裁切与收起中断**：
   - **`FloatingCapsuleController.swift` 紧凑透明边距**：`NSPanel` 相比胶囊本体在四周预留紧凑纯透明边距（例如水平 `6pt`、垂直 `8pt`，`alpha == 0`），确保入场 `offset(y: -6)` 与拖拽 `scaleEffect(1.02)` 永不被窗口矩形裁切，同时保持透明区跨应用穿透（并复测 WindowServer 命中）。
   - **悬停延迟缩窗**：悬停展开立即扩大 `panel.frame`；悬停收起时延迟至 `FlowMotion.morph` 动画结束后再缩小 `panel.frame`（中途光标移回立即取消缩窗任务），避免首帧硬切按钮。
3. **主面板材质一致、原生弹窗动画与中文输入法焦点**：
   - 启用 `NSPopover.hasFullSizeContent`。主面板与时间线共用一个随系统外观变化的不透明背景。只有背景延伸到箭头，交互内容遵循安全区域，首次点击前后使用同一底色。
   - `MenuBarController` 按系统 Reduce Motion 恢复 `popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`。
   - **时间线文本输入与中文 IME 兼容**：当用户在主面板时间线点击输入框（自由专注补名或空白间隙 `+ 补充`）时，允许 `NSPopover` 窗口正常成为 key window 接收中文拼音输入，关闭弹窗后绝不残留激活态；非激活的 `FloatingCapsulePanel` 全程独立隔离，保持 `canBecomeKey = false`。
4. **打包脚本接入正式图标（`scripts/build-app.sh`）**：
   - 保持 `build/Flow.app` 为唯一保留的应用包路径；
   - 拷贝 `Resources/AppIcon.icns` 至 `build/Flow.app/Contents/Resources/AppIcon.icns`，并在 `Info.plist` 中声明 `<key>CFBundleIconFile</key><string>AppIcon</string>`，最后执行代码签名。

---

## 5. 单元测试契约（`FlowCoreTests`，共 5 组套件）

全部测试仅依赖 `FlowCore`，不依赖真实系统时钟、AppKit 窗口或系统 Reminders 权限：

1. **`TimerEngineTests`**：完整闭环、暂停保真、睡眠剔除 vs 休息墙钟、唤醒防漂移、未达标禁转休息，以及**未达标中途取消/退出 `< 300s` 不发事件、`≥ 300s` 幂等发出 `.partialFocusEnded`**。
2. **`FlowStoreTests`**：达标即落盘与退出幂等结算、跨午夜归属达标当天、达标后调本次休息时长、**1–3 项多选上限与活动态增删事项同步至记录**、「下一轮」多提醒逐项有效性校验与临时标签不继承、静音门控。
3. **`TimelineTests`**：
   - 空白间隙识别（`< 15m` 不生成间隙、`≥ 15m` 精准生成间隙、重叠边界不产生负间隙）；
   - 最大余额法分配：`allocateSeconds` 覆盖 1/2/3 项默认均分、余数补齐、`7:3`/`8:2`/`5:3:2` 与自定义权重、延展增时等比更新，断言任意输入 `sum == total`；
   - 按事项聚合排序（含「自由专注」归并、并行段标记、总时长严格等于各条记录之和）；
   - `TimelineReviewStore` 日期翻页（禁翻未来日）、手动补录时间钳制（当日 `00:00–23:59` 且 `end > start`）、仅手动条目可删、真实专注与片段拒绝删除；
   - `markdownReport` 输出结构校验与旧版 `flow.stats.*` `UserDefaults` 兼容迁移测试。
4. **`RemindersAndSettingsTests`**：高优先级（`1...4`）过滤排序、时长钳制与持久化恢复。
5. **`CapsulePlacementTests`**：首启右上角安全区、`≤ 18pt → 14pt` 边缘吸附、多屏回弹、左右象限锚定。
