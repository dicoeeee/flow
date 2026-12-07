# Flow — 苹果级动效与状态变化设计规范

## 1. 核心动效哲学

- **解释变化，而非装饰**：每一处动效都必须回答「它从哪来、到哪去、和什么有关」。
- **单一动效语言**：全项目所有视图统一引用 `FlowMotion` 令牌，严禁在各个 View 中随意手写分散的曲线和时长。
- **克制、跟手、可打断**：高频操作更快更轻；拖拽与比例条分界点 1:1 零延迟跟手；任何动画进行到一半再次触发操作，都能流畅接管而无跳帧或状态错乱。
- **性能与无障碍并重**：零不必要的每帧布局重排，严格遵循系统「减少动态效果（Reduce Motion）」——**不仅切换缓动曲线，还显式移除位移（`.move` / `.offset`）与缩放（`.scaleEffect`）动画**，在深浅色与多屏布局下均保持零抖动、零裁切、零溢出。

---

## 2. 统一动效语言（`FlowMotion`）

在 `Sources/Flow/Design/FlowTheme.swift` 中集中定义 `FlowMotion`，所有方法接受 `reduceMotion: Bool` 参数：

| 令牌 | 标准曲线 | Reduce Motion 降级 | 适用场景 |
|---|---|---|---|
| `FlowMotion.tactile` | `.spring(response: 0.22, dampingFraction: 0.82)` | `.easeOut(duration: 0.12)` | 按钮按下/回弹、任务行选中/取消、静音与图标切换、悬停操作浮现、复制成功反馈 |
| `FlowMotion.morph` | `.spring(response: 0.34, dampingFraction: 0.86)` | `.easeInOut(duration: 0.16)` | 悬浮胶囊宽度伸缩、预设档位切换、自定义区展开/收起、防误触 `结束?`/`删除?` 变形、主面板↔每日时间线切换、日期翻页、间隙补录与比例分配区展开 |
| `FlowMotion.surface` | `.spring(response: 0.42, dampingFraction: 0.88)` | `.easeInOut(duration: 0.18)` | 胶囊入场/退场、专注→心流延展→休息大阶段色相与微环过渡、拖拽松手边缘吸附、新条目融入时间线 |
| `FlowMotion.digit` | `.snappy(duration: 0.26, extraBounce: 0.0)` | `nil`（无滚动直接切换） | 倒计时 / 正计时逐秒数字滚动、进度微环平滑推进、自定义分钟数加减、多任务分配分钟更新 |
| `FlowMotion.breathe` | CoreAnimation `opacity` `0.22 ↔ 0.58`（`2.6s` `easeInEaseOut` 往复） | 关闭动画（静态柔和暖光） | 仅用于 `flowOvertime` 心流延展态的外缘微光呼吸（RenderServer 缓存层合成） |

---

## 3. 全量状态变化动效清单（按状态变化索引）

所有实现必须逐条覆盖以下 13 类状态变化，并严格执行对应的 Reduce Motion 行为与无裁切保障：

### 3.1 数值跳动与微进度环（倒计时 / 心流延展 / 自定义分钟）
- **标准表现**：
  - 全应用计时数字强制 `.monospacedDigit()`，杜绝横向抖动。
  - `focusing` 与 `breaking` 倒计时使用 `.contentTransition(.numericText(countsDown: true))` 配合 `FlowMotion.digit` 向下翻滚；`flowOvertime` 使用 `countsDown: false` 向上滚动。
  - `ProgressRing` 对 `progress` 同步应用 `FlowMotion.digit` 平滑插值，微弧随秒数自然推进而非逐秒硬跳。
- **Reduce Motion**：移除 `.numericText` 滚动过渡（`.contentTransition(.identity)`），直接切换数字与进度弧。

### 3.2 悬浮胶囊出现与消失（零窗口裁切）
- **标准表现**：
  - 入场：在目标安全坐标上以 `scaleEffect(0.92 → 1.0)` + `offset(y: -6 → 0)` + `opacity(0 → 1)` 使用 `FlowMotion.surface` 平滑落地。**`NSPanel` 必须预留紧凑纯透明安全边距（`alpha == 0`），严禁将入场 `offset(y: -6)` 或拖拽抬升裁切在窗口边界上**。
  - 退场：反向收敛（`1.0 → 0.94`，`opacity 1 → 0`），动画结束后再 `orderOut` 隐藏 `NSPanel`。
  - **可打断性**：退场未完成时重启专注，立即取消待执行 `orderOut` 从当前帧无缝回弹至 `1.0`。
- **Reduce Motion**：移除 `scaleEffect` 与 `offset(y:)`，仅执行纯 `opacity` 淡入淡出。

### 3.3 专注倒计时 → 心流延展（核心阶段跃迁）
- **标准表现**：主题语义色以 `FlowMotion.surface` 从沉静靛蓝过渡为温润琥珀金；微进度环溶入暖色外缘柔和光晕，启动 GPU 合成 `FlowMotion.breathe`；计时从 `00:00` 切为向上滚动的 `+00:01`，同步播放轻柔钵声。
- **Reduce Motion**：关闭呼吸循环动画，展示静态柔和琥珀微环与色相切换。

### 3.4 心流延展 → 休息中 → 休息结束
- **标准表现**：进入 `breaking` 光晕收敛、切为鼠尾草绿并重充进度环；进入 `breakCompleted` 闭合为完成环并以 `FlowMotion.morph` 展露「休息结束」与常显的「下一轮 / 关闭」。
- **Reduce Motion**：色相与控件仅执行快速 `.opacity` 交叉淡入，无弹性过冲或缩放。

### 3.5 悬浮胶囊：静默态 ↔ 悬停态（象限锚定 + 收起防裁切）
- **标准表现**：
  - **零延迟进入 + 120ms 离场宽容**：移入立刻以 `FlowMotion.morph` 展开控制区；移出延迟 `120ms` 收起（期间移回立即取消）。
  - **屏幕象限锚定**：右半屏右边缘锚定、向左展开；左半屏左边缘锚定、向右展开。
  - **收起窗口防裁切**：悬停展开时立即扩充 `panel.frame` 以容纳目标宽度；**悬停收起时必须等待 `FlowMotion.morph` 收起动画完成后再缩小 `panel.frame`**（期间光标重新移入立即取消待缩窗任务），严禁在动画首帧立刻切掉正在收起的按钮。
  - 展开控件使用 `opacity` + 轻微 `scale(0.92 → 1.0)`。
- **Reduce Motion**：展开控件改用纯 `.transition(.opacity)`（移除 `scale`）。

### 3.6 悬浮胶囊：直接拖拽与屏幕边缘轻吸附
- **标准表现**：
  - 拖拽中 `NSPanel` 原点 1:1 零延迟跟手；胶囊轻微抬升（`scaleEffect(1.02)`，须完整落于透明边距内不裁切）；位移超 `3pt` 立刻收起悬停操作区。
  - 松手后钳制至 `visibleFrame` 内，距四边 `≤ 18pt` 时平滑阻尼吸附至 `14pt` 留白；吸附中途再次按下立即中断跟手。
- **Reduce Motion**：移除拖拽抬升 `scaleEffect(1.02)`；松手边缘吸附不带弹性过冲，直接就地对齐。

### 3.7 按钮按下触感与主弹窗原生动画
- **标准表现**：
  - 全项目统一 `FlowTactileButtonStyle`：按下瞬间以 `FlowMotion.tactile` 缩放至 `0.96` 并微深底色，松开干脆回弹。
  - 菜单栏 `NSPopover` 恢复 macOS 原生弹窗开关过渡（`popover.animates = !reduceMotion`），不生硬闪现。
- **Reduce Motion**：移除按钮 `scaleEffect(0.96)`（保留即时色彩微深）；禁用弹窗动画。

### 3.8 图标语义变形
- **标准表现**：暂停 ↔ 继续、声音开启 ↔ 静音、自定义收起 ↔ 展开、复制 ↔ 已复制对勾统一使用 `.contentTransition(.symbolEffect(.replace))` 配合 `FlowMotion.tactile`。
- **Reduce Motion**：降级为 `.contentTransition(.opacity)`。

### 3.9 防误触二次确认变形（`结束?` / `删除?`）
- **标准表现**：以 `FlowMotion.morph` 就地平滑扩展为柔和珊瑚红确认芯片；3 秒内未二次点击自动优雅折回。
- **Reduce Motion**：纯 `.transition(.opacity)` 与非弹性平滑切换。

### 3.10 主面板：预设档位滑块与自定义区就地展开
- **标准表现**：预设档位选中背景使用 `matchedGeometryEffect(id: "presetPill", in: ns)` 配合 `FlowMotion.morph` 物理滑行；自定义区以 `.transition(.opacity.combined(with: .move(edge: .top)))` + `.clipped()` 平滑展开。
- **Reduce Motion**：禁用 `matchedGeometryEffect` 滑行位移改用 `.opacity`；自定义区显式改用纯 `.transition(.opacity)`（严禁保留 `.move(edge: .top)`）。

### 3.11 提醒事项加载、多选、权限与空态切换
- **标准表现**：
  - `< 150ms` 不闪烁加载态（由 `RemindersSectionView` 本地控制）；
  - 点击提醒行时微色点平滑扩展为专注高亮环（支持 1–3 项），再点收回；
  - 四态切换通过 `FlowMotion.morph` 交叉淡入。
- **Reduce Motion**：移除微色点缩放回弹，保留纯 `.opacity` 与色彩状态切换。

### 3.12 今日统计浮现与更新
- **标准表现**：从 `时间线 ›` 切换为 `今日 1 次专注 · 共 X 心流 ›` 时以 `FlowMotion.surface` 平滑过渡；后续数字更新通过 `.numericText(countsDown: false)` 温和上滚。
- **Reduce Motion**：纯 `.opacity` 过渡，数字无滚动直接更新。

### 3.13 每日时间线回顾、间隙补录与多任务快速分配
- **标准表现**：
  - **主面板 ↔ 每日回顾**：`FlowMotion.morph` 配合 `16pt` 轻柔水平推入/退出 + 淡入，清晰表达钻入详情与返回层级。
  - **日期翻页（`‹ 今天 ›`）**：往过去翻页内容轻向右滑淡入、往今天翻页轻向左滑淡入（`12pt`，`FlowMotion.morph`）。
  - **空白间隙 `+ 补充` 与条目编辑区展开**：`FlowMotion.morph` 搭配 `FlowMotion.panelSection` 就地平滑展开紧凑输入条或比例分配区；新条目保存后以 `FlowMotion.surface` 融入时间线，顶部占比色条平滑重新插值各段宽度。
  - **多任务分段比例条拖拽**：同一次拖动锁定按下位置最近的分界手柄。手柄与色块边界 **1:1 直接跟手**，事项名旁即时显示按 5 分钟 / 短段 1 分钟步进吸附的时长，松手时保存一次。点击 `均分` / `7:3` / `8:2` / `5:3:2` 芯片时，色条宽度以 `FlowMotion.morph` 过渡，行内时长以 `FlowMotion.digit` 更新。
  - **一键复制**：按钮图标以 `FlowMotion.symbol` 变形为鼠尾草绿 `checkmark` 并淡入 `已复制`，1.8 秒后平滑复原。
- **Reduce Motion**：主面板↔回顾、日期翻页、补录与分配区展开均**显式移除 `.move` / `.offset` / `.scaleEffect`，改用纯 `.opacity`**；比例条拖动手柄取消按压缩放但保持 1:1 跟手，点击快捷芯片平稳过渡色宽，分钟数字无滚动直接切换。

---

## 4. 性能与防退化硬指标

1. **零空闲开销**：在 `idle`、`paused`、`breakCompleted` 态不运行任何周期性 Timer 或 DisplayLink，独立启动 Release `build/Flow.app` 静置 60 秒平均 CPU `< 1%`。
2. **低频驱动、局部刷新、GPU 合成**：
   - 运行态仅以 `1 Hz` 驱动秒级刷新；**`store.seconds` 必须下沉至独立叶子视图读取**，严禁每秒重建整棵 `FloatingCapsuleView` 或每秒触发 `BreathingHalo.updateNSView`。
   - `MenuBarController` 缓存每状态图标，不每秒重复构造 `NSImage` / `SymbolConfiguration`。
   - 呼吸光晕严禁逐帧动画 `shadow(radius:)`；预绘静态柔光层，由 CoreAnimation RenderServer 仅对 `opacity` 做合成动画。
   - **独立启动 Release `build/Flow.app` 的 `flowOvertime` 60 秒平均 CPU 目标显著降低至轻量化水平（建议 `< 3%`）并实测回报**。
3. **长列表流畅**：提醒事项列表与每日时间线均使用 `ScrollView` + `LazyVStack` + 稳定唯一 `id` 并限制最大高度；50 条高优先级提醒或数十条全天时间线滚动流畅无明显卡顿。
4. **多环境一致**：在浅色模式、深色模式、单屏/多屏、以及开启系统「减少动态效果」下均需验证通过。
