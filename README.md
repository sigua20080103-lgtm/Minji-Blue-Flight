# Minji · Blue Flight

一只跟着鼠标飞的 Minji 桌宠。移动鼠标时她会转身跟飞，停下时偶尔会掉到桌面底部，再一路跑回来。

[**下载 Minji 1.4 · Apple 芯片版（ZIP，约 1 MB）**](https://github.com/sigua20080103-lgtm/Minji-Blue-Flight/releases/download/v1.4/Minji-1.4-Apple-Silicon.zip) · [版本说明](https://github.com/sigua20080103-lgtm/Minji-Blue-Flight/releases/tag/v1.4) · [使用说明](docs/使用说明.txt)

![Minji 跟随鼠标转身、掉落、跑回并挥手](docs/preview.gif)

## 安装

适用于 **Apple 芯片 Mac，macOS 13 或更高版本**。解压后把 `Minji.app` 拖到「应用程序」，双击打开。点击屏幕顶部菜单栏的小蓝心可以调整大小、暂停、开启登录启动或退出。应用保留系统指针，角色不会拦截鼠标点击。

当前版本使用本地签名，未经 Apple 公证。如果系统提示无法验证开发者，请先核实来源并阅读 [Apple 官方说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

## 试试这几个动作

| 操作 | Minji 的反应 |
| --- | --- |
| 移动或拖动鼠标 | 随方向转身，减速时轻轻回弹，在屏幕下缘从侧面绕过指针 |
| 轻点左键 | 随机送爱心、眨眼挥手、连跳、转圈或跟着音符跳舞，每轮五种 |
| 移动后停下 | 约 1 秒后表演一次。保持静止时，从上一次点击动作或表演结束后休息 8～14 秒 |
| 蓝心 → 表演一次 | 选择掉落跑回、绕星飞行、翻跟头、挥手、打盹或爱心三连 |
| 蓝心 → 聆听一些njs | 先飞到程序坞的「音乐」图标，再发出播放请求，随后带着音符飞回鼠标 |

蓝心菜单还支持四档大小、关闭随机动作、静止隐藏，以及换成本机图片或动图。

## 音乐与权限

只有点「聆听一些njs」才会调用「音乐」。如果 macOS 询问是否允许控制「音乐」，可自行选择。其他互动不依赖这项权限。

- 优先播放资料库里名称含 NewJeans、New Jeans 或名为 njs 的 NewJeans 专属歌单。找不到时，从资料库随机播放一首 NewJeans 歌曲。
- 没有匹配歌曲或未授权时，会尝试打开 Apple Music 的《NewJeans Essentials》，可手动点播放。在线内容取决于账号、订阅、地区和网络。
- 程序坞自动隐藏时，落点会短暂显示系统「音乐」图标。已有辅助功能权限时可读取图标位置，否则会估算，可能与实际位置略有出入。应用不会更改程序坞设置。

## 从源码构建

需要 Apple 芯片 Mac 和 Xcode Command Line Tools。在仓库根目录执行以下命令。

```sh
zsh work/build.sh
open outputs/Minji.app
```

运行运动轨迹、点击、待机间隔和程序坞落点测试。

```sh
zsh work/quality.zsh
```

角色由 Swift 和 Core Graphics 绘制。跟随逻辑见 [Motion.swift](work/Motion.swift)，表演与飞行见 [Play.swift](work/Play.swift)，菜单与窗口见 [Flight.swift](work/Flight.swift)，音乐联动见 [Music.swift](work/Music.swift) 和 [Listen.applescript](work/Listen.applescript)。

这是以 NewJeans × The Powerpuff Girls 联名形象为灵感的非官方粉丝作品。仓库不包含参考照片或音乐文件。
