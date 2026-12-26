<a id="readme-top"></a>
<div align="center">
  <img src="docs/images/icon.png" alt="Cat Cursor 应用图标" width="96" height="96">
  <h1>Cat Cursor</h1>
  <p>住在 Mac 菜单栏里的小猫。移动鼠标时它会追上来，拖动窗口时它会伸爪抓住，停下来就趴着睡觉。</p>
  <p>
    <a href="https://github.com/0xlau/CatCursor/releases/latest"><img alt="最新版本" src="https://img.shields.io/github/v/release/0xlau/CatCursor?color=21564d&amp;label=download"></a>
    <a href="https://github.com/0xlau/CatCursor/actions/workflows/macos.yml"><img alt="构建状态" src="https://github.com/0xlau/CatCursor/actions/workflows/macos.yml/badge.svg?branch=main"></a>
    <img alt="macOS 14 或更高版本" src="https://img.shields.io/badge/macOS-14%2B-353535?logo=apple">
    <a href="#许可"><img alt="Mac 客户端采用 MIT 许可" src="https://img.shields.io/badge/macOS_app-MIT-d79626"></a>
  </p>
  <p>
    <strong><a href="https://github.com/0xlau/CatCursor/releases/latest/download/CatCursor-macOS-universal.dmg">下载 Mac 版 ↓</a></strong>
    · <a href="README.md">English</a>
    · <a href="https://github.com/0xlau/CatCursor/issues/new?template=bug.yml">反馈问题</a>
    · <a href="https://github.com/0xlau/CatCursor/issues/new?template=idea.yml">提出建议</a>
  </p>
  <img src="docs/images/demo.gif" width="880" alt="橘猫喵喵叫，黑猫追着光标跑，点击时伸出爪子。">
</div>

<details>
  <summary>目录</summary>
  <ol>
    <li><a href="#关于项目">关于项目</a></li>
    <li><a href="#安装">安装</a></li>
    <li><a href="#使用">使用</a></li>
    <li><a href="#从源码构建">从源码构建</a></li>
    <li><a href="#计划">计划</a></li>
    <li><a href="#参与贡献">参与贡献</a></li>
    <li><a href="#许可">许可</a></li>
    <li><a href="#联系与致谢">联系与致谢</a></li>
  </ol>
</details>

## 关于项目

Cat Cursor 用一个支持点击穿透的透明浮窗，让小猫跟着鼠标穿梭在不同应用之间。正常点击、选字、拖文件仍由下面的应用处理。

macOS 客户端使用 Swift、AppKit、SwiftUI 和 WebKit 开发。小猫与动画引擎由 [@bitan_builds](https://x.com/bitan_builds) 创作。这个独立的 Mac 版本受 [Cat cursor 网页](https://cat-cursor-xi.vercel.app/#play) 启发。

## 安装

适用于 **macOS 14 Sonoma 及以上**。Apple 芯片与 Intel Mac 使用同一个安装包。

1. 下载 [DMG 安装包](https://github.com/0xlau/CatCursor/releases/latest/download/CatCursor-macOS-universal.dmg) 或 [ZIP 压缩包](https://github.com/0xlau/CatCursor/releases/latest/download/CatCursor-macOS-universal.zip)。
2. 打开磁盘映像或解压 ZIP，将 **Cat Cursor.app** 拖入「应用程序」。
3. 启动后，在菜单栏寻找猫头图标。应用没有常驻的 Dock 窗口。

> **自 v1.0.2 起**，官方 DMG 和两种下载包中的应用均由 **PEIQIANG LIU** 的个人 Developer ID（团队 `ZK7D6M3F8L`）签名，并已通过 Apple 公证。旧版 v1.0.0 和本地开发构建使用临时签名。

<details>
<summary>如何校验下载文件</summary>

将同一版本的 [SHA256SUMS](https://github.com/0xlau/CatCursor/releases/latest/download/SHA256SUMS) 和安装包保存在「下载」目录。在终端运行以下命令。若下载 ZIP，请将命令里的 dmg 换为 zip。

```sh
cd ~/Downloads
grep '  CatCursor-macOS-universal[.]dmg$' SHA256SUMS | shasum -a 256 -c -
```

输出末尾应该显示 `OK`。校验和可以检查文件是否完整，无法证明开发者身份。

</details>

## 使用

<img align="right" width="340" src="docs/images/pointer-settings-zh.png" alt="光标样式、黑点大小、跟随速度和静止时的设置">

点击 **菜单栏猫头 → 设置…**，选择猫咪和光标样式。也可以在菜单里直接切换小黑点、暂停小猫或退出。

**让小猫追着跑。** 把「最大跟随速度」往左调，快速移动鼠标。拖动窗口时，小猫会用前爪抓住拖拽点，松手后接着追。

**让小猫抓住球。** 打开「小黑点」和「静止 1 秒后隐藏光标」。停一会儿，小猫就会按住球，拨到身下睡觉。轻轻一挪，它会低头找球。挪得快，它就直接追上来。

关掉「交互提示」，小黑点就不会变形。想让光标一直显示，可以关闭自动隐藏。

<br clear="right">

| 操作 | 小猫的反应 |
| --- | --- |
| 慢慢移动、快速移动 | 散步、奔跑、跳跃 |
| 左键、右键、中键 | 左爪、右爪、双爪拍击 |
| 长按并拖动 | 前爪抓住，后腿交替迈步 |
| 鼠标滚轮、触控板滚动 | 翻滚 |
| 调节输出音量 | 显示喵叫动画，取决于音频设备支持 |
| 轻摇、快速来回摇晃 | 打呼噜转圈、转晕跌倒 |
| 启动其他应用 | 短暂显示等待动画 |
| 停止移动、再次移动 | 趴下睡觉，醒来后低头找球或起身追赶 |

**隐私**　两只猫及动画均随应用内置，首次启动也可以离线使用。客户端在本机读取指针位置、鼠标按键状态、滚动事件、应用启动事件及输出音量变化。为识别光标形状、调度中心和系统弹窗，应用会在本机检查光标图像及窗口所属进程、层级和位置大小。不会读取窗口标题、截取屏幕、读取被拖动文件的内容、录音、记录输入的文字或发送使用统计。操作菜单和设置时会暂时恢复系统光标。macOS 或其他应用有时会让系统光标重新出现。

## 从源码构建

需要安装 Xcode 26 或更高版本、Swift 6.2 或更高版本和命令行工具。

```sh
git clone https://github.com/0xlau/CatCursor.git
cd CatCursor
swift test
./scripts/build.sh
open "dist/Cat Cursor.app"
```

运行 `./scripts/package.sh` 可在 `dist/` 生成通用 DMG、ZIP 及校验文件。更多细节请看[开发指南](CONTRIBUTING.md)和 [GitHub Actions 工作流](.github/workflows/macos.yml)。

## 计划

- [x] 点击穿透、拖拽、手势和两种外观
- [x] 英文和简体中文界面
- [ ] 增加高对比度指针选项
- [x] Developer ID 签名与 Apple 公证

## 参与贡献

欢迎提交范围明确的改进。可以先阅读[贡献指南](CONTRIBUTING.md)，或在 [Issues](https://github.com/0xlau/CatCursor/issues) 里反馈问题。

## 许可

macOS 集成代码采用 [MIT 许可](LICENSE)。原作者的猫咪设计和动画引擎经授权随应用分发，不在本项目 MIT 许可范围内，详见[第三方声明](THIRD_PARTY_NOTICES.md)。

## 联系与致谢

- 维护者 [0xlau](https://github.com/0xlau) · [反馈与建议](https://github.com/0xlau/CatCursor/issues) · [发布记录](https://github.com/0xlau/CatCursor/releases)
- 感谢原作者 **[@bitan_builds](https://x.com/bitan_builds)** 创作了这两只猫和灵动的动画。[原版 Cat cursor](https://cat-cursor-xi.vercel.app/#play) 是这个 macOS 项目的灵感来源。
- 本文档采用 [@othneildrew](https://github.com/othneildrew) 的 [Best-README-Template](https://github.com/othneildrew/Best-README-Template) 结构。

<p align="right"><a href="#readme-top">回到顶部 ↑</a></p>
