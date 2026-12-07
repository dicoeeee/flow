# Flow

Flow 是一款原生 macOS 菜单栏番茄钟。如果 25 分钟到了，你还在写作或调试代码，Flow 会轻响一声，屏幕角落的胶囊随即开始正计时。等手头这段工作做完再休息，多用的几分钟也会记入当天的时间线。

**[下载最新版 Flow](https://github.com/dicoeeee/flow/releases/latest)** · Apple Silicon（M 系列）· macOS 14 或更新版本

![在文稿里写作时，屏幕角落的悬浮胶囊显示剩余 24 分 53 秒和本轮的 3 个事项](docs/screenshots/capsule.png)

## 安装与首次打开

1. 在发布页的 **Assets** 中下载名称以 `macOS-arm64.zip` 结尾的文件，解压后把 `Flow.app` 拖进「应用程序」。
2. 双击 Flow，在屏幕顶部的**菜单栏**找到它。选好时长，点「开始专注」即可。

发布包使用临时签名，尚未经过 Apple 公证。若首次打开时 macOS 提示无法验证 Flow，请先确认安装包来自本仓库，再到「系统设置 → 隐私与安全性」，为 Flow 选择「仍要打开」。[Apple 的首次打开说明](https://support.apple.com/zh-cn/102445)

## 一轮专注

| 开始时选好时长和事项 | 到点后继续，或去休息 |
| --- | --- |
| ![浅色主面板，选中 25 分钟专注、5 分钟休息和 3 个高优先级提醒事项](docs/screenshots/focus.png) | ![深色面板进入心流延展，胶囊显示 +00:03，可选择去休息或完成](docs/screenshots/overtime.png) |

- **选时长。** 默认专注 25 分钟、休息 5 分钟，也可以选 45/10、60/15，或自定义专注与休息时长。
- **选事项。** 可以直接开始自由专注，也可以从 macOS「提醒事项」选最多 3 项，共用本轮计时。Flow 只读未完成的高优先级提醒，授权是可选的。
- **按自己的节奏结束。** 胶囊在全屏应用上方也能看到。到点时 Flow 记下本轮专注并进入「心流延展」，点「去休息」会开始休息倒计时，点「完成」则结束本轮。Mac 睡眠期间的时间会从专注和延展中扣除。

## 回顾一天的时间

点主面板底部的「时间线」或今日专注统计进入回顾。默认显示今天，点日期左侧的箭头可以翻看昨天和更早的记录。历史保存在本机的 `~/Library/Application Support/Flow/timeline.json`。

一段 50 分钟的工作可以同时涉及设计评审和构建验证。Flow 默认均分，在记录里点 `7:3` 就能改成 **35 分钟和 15 分钟**，也可以直接拖动色条分界。两项加起来仍是实际投入的 50 分钟。

![每日时间线中，设计评审分到 35 分钟，验证并行构建分到 15 分钟，下方还有 30 分钟空档可补充](docs/screenshots/timeline-allocation.png)

提前结束且已专注满 5 分钟的记录会标为「片段」。两条记录之间有至少 15 分钟空档时，点「+ 补充」就能记下那段时间做了什么。右上角的复制按钮会把当天总览、事项分布和时间线一起复制为 Markdown。

## 从源码运行

需要 macOS 14 或更新版本，以及支持 Swift 6 的 Xcode 或 Command Line Tools。

```sh
git clone https://github.com/dicoeeee/flow.git
cd flow
./scripts/build-app.sh
open build/Flow.app
```

## 开发与发布

`Sources/Flow` 包含 SwiftUI 界面与 macOS 系统集成，`Sources/FlowCore` 包含计时、时间分配和本地持久化逻辑。运行与 CI 相同的严格并发测试即可验证改动。[架构文档](docs/architecture.md)

```sh
swift test -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
```

推送到 `main`、向 `main` 提交 PR 或手动运行工作流时，GitHub Actions 会测试并构建应用。发布由 `vX.Y.Z` 格式的新标签触发。以下以 `v0.0.2` 为例，在待发布提交已合入 `main` 且 CI 通过后执行。

```sh
git switch main
git pull --ff-only
git tag -a v0.0.2 -m "Flow 0.0.2"
git push origin v0.0.2
```

标签构建会发布 Apple Silicon ZIP 和同名 `.sha256` 校验文件。要先在 Apple Silicon Mac 上验证打包，可运行 `bash scripts/package-release.sh v0.0.2`，产物位于 `build/releases/v0.0.2/`。[构建记录](https://github.com/dicoeeee/flow/actions) · [首版发布说明](docs/releases/v0.0.1.md)

## 许可证

[MIT](LICENSE)
