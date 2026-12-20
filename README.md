# glMusic for iOS

> 让好音乐，发生。

glMusic 的 iOS 版 —— 一个用 SwiftUI 写的网易云音乐第三方客户端，磨砂玻璃界面、多主题配色，带桌面小组件。本分支（`glmusic-ios`）是 iOS 版源码，macOS 版在仓库的默认分支。

## 截图

<p>
  <img src="docs/screenshots/discover.jpg" width="200" alt="发现" />
  <img src="docs/screenshots/playlists.jpg" width="200" alt="歌单" />
  <img src="docs/screenshots/library.jpg" width="200" alt="我的音乐库" />
  <img src="docs/screenshots/search.jpg" width="200" alt="搜索" />
</p>

<p>
  <img src="docs/screenshots/widget.jpg" width="300" alt="桌面小组件" />
</p>

## 功能

- **发现**：为你推荐（Banner、推荐歌单、推荐新歌）、新歌、歌单（分类筛选）、排行榜
- **搜索**：单曲 / 歌单 / 专辑 / 歌手，VIP 与本地标记、下载状态一目了然
- **我的音乐库**
  - 本地音乐：导入本地音频，筛选与排序
  - 自建歌单：本地自建歌单 + 登录后同步网易云账号创建的歌单（含「我喜欢的音乐」）
  - 本地收藏：本地收藏的歌单 + 网易云账号收藏的歌单
  - 专辑收藏
- **歌单 / 专辑 / 歌手详情**：磨砂玻璃固定头部，列表从头部底下穿过；左边缘右滑返回；大歌单懒加载，几百首滑动也不卡
- **播放**：播放队列、顺序 / 单曲循环 / 随机、歌词、下载
- **主题**：6 套主题配色（珊瑚绯红、海风薄荷、晴空蔚蓝、鼠尾草绿、薰衣草紫、落日柑橘），亮 / 暗模式自适应，全局磨砂玻璃卡片
- **桌面小组件**：小 / 中 / 大三种尺寸，封面氛围背景、播放进度、上一首 / 下一首封面排（点封面切歌）、接下来播放列表

## 技术栈

- SwiftUI + SwiftData
- 网易云音乐接口：[NeteaseCloudMusicAPI-Swift](https://github.com/Lincb522/NeteaseCloudMusicAPI-Swift)（Swift Package）
- WidgetKit + App Intents（小组件播放控制），App Group 同步播放状态

## 工程结构

```
glMusic-ios/
├── glMusic-ios/          # App 源码（Views / Services / Models）
├── glMusicWidget/        # 桌面小组件
└── glMusicWidgetShared/  # App 与小组件共享代码
```

## 运行

1. 用 Xcode 打开 `glMusic-ios.xcodeproj`
2. 选择你的 iPhone 或模拟器，⌘R 运行
3. 在 App 内登录网易云账号（扫码登录），即可同步创建 / 收藏的歌单

> 部署目标 iOS 27.2，需要较新的 Xcode。

## 说明

本项目为个人学习作品，与网易云音乐官方无关。音乐版权归原权利方所有，请支持正版。
