# Flow

Flow 是一款原生 macOS 菜单栏番茄钟。专注倒计时归零后，它会轻声提示并继续正计时，不抢走当前应用的焦点。你可以继续手头的工作，等到合适的时候再休息。

## 功能

- 从菜单栏开始专注，用悬浮计时胶囊查看进度。
- 可选地从 macOS「提醒事项」选择未完成的高优先级任务作为专注目标。Flow 只读取提醒，不会修改或完成任务；不授权也能使用计时器。
- 在每日时间线中回顾专注记录，并复制为 Markdown。

## 从源码运行

需要 macOS 14 或更新版本，以及支持 Swift 6 的 Xcode 或 Command Line Tools。

```sh
git clone https://github.com/dicoeeee/flow.git
cd flow
./scripts/build-app.sh
open build/Flow.app
```

打开后请在屏幕顶部的菜单栏寻找 Flow；它不会显示在 Dock 中。以上命令生成的是本地运行包，不是 Apple 公证过的下载版本。

## 开发

```sh
swift test
```

`Sources/Flow` 包含应用界面和系统集成，`Sources/FlowCore` 包含计时、任务分配和时间线逻辑。详见[架构文档](docs/architecture.md)。

## 许可证

[MIT](LICENSE)
