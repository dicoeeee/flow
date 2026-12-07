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

## 自动构建与发布

GitHub Actions 会在向 `main` 推送、向 `main` 提交 PR 或手动运行时执行测试并构建应用；这些操作不会发布 Release。

要发布新版本，先确认待发布的提交已进入 `main` 且测试通过，然后在该提交上创建并推送 `vX.Y.Z` 格式的标签。例如：

```sh
git switch main
git pull --ff-only
git tag -a v0.0.2 -m "Flow 0.0.2"
git push origin v0.0.2
```

推送标签后，[Actions](https://github.com/dicoeeee/flow/actions) 会测试标签对应的提交、将版本号写入 `Flow.app`，然后把 Apple Silicon ZIP 和 SHA-256 校验文件发布到 [GitHub Releases](https://github.com/dicoeeee/flow/releases)。下载包使用临时签名、未经 Apple 公证；发布说明会附上首次打开的操作。标签版本应使用尚未发布的版本号。

如需先在本机验证打包而不发布，在 Apple Silicon Mac 上运行 `bash scripts/package-release.sh v0.0.2`，输出在 `build/releases/v0.0.2/`。

## 许可证

[MIT](LICENSE)
