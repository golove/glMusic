<p align="center">
  <img src="docs/logo.png" width="128" height="128" alt="glMusic Icon" />
</p>

<h1 align="center">glMusic-flutter</h1>

<p align="center">
  <strong>基于 Flutter + Rust 构建的跨平台原生高颜值网易云音乐桌面客户端</strong><br>
  传承 glMusic (macOS 版) Apple Music 视觉质感，集成 <code>ncm-api-rs v0.1.0</code> 原生 Rust 核心服务与智能换源解灰引擎。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-Windows%20%2F%20macOS%20%2F%20Linux-0078d4?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/UI-Flutter-02569B?style=flat-square&logo=flutter" alt="UI" />
  <img src="https://img.shields.io/badge/Backend-Rust%20%2F%20Axum-F05138?style=flat-square&logo=rust" alt="Backend" />
  <img src="https://img.shields.io/badge/API-ncm--api--rs%20v0.1.0-brightgreen?style=flat-square" alt="API" />
  <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="License" />
</p>

<p align="center">

  


</p>

## ![alt text](camera.macro.png) 程序截图

<table>
  <tr>
    <td>  <img width="500" alt="Screenshot 2026-12-20 at 21 13 59" src="https://github.com/user-attachments/assets/26398143-7452-4a60-89ef-11b4f3a45813" /></td>
    <td><img width="500"  alt="Screenshot 2026-12-20 at 21 14 43" src="https://github.com/user-attachments/assets/c8040249-2dd8-4e89-8321-25cdca180b15" /></td>
  </tr>
  <tr>
    <td>  <img width="500"  alt="Screenshot 2026-12-20 at 21 15 14" src="https://github.com/user-attachments/assets/ecc6c8c8-4bf0-4919-9bfa-8d9485951713" /></td>
    <td>  <img width="500"  alt="Screenshot 2026-12-20 at 21 14 35" src="https://github.com/user-attachments/assets/180f02d8-4234-4ae1-9d9d-8e6449f0b7a8" /></td>
  </tr>
 
</table>

---

## 📖 项目简介

本项目采用 **Flutter 桌面端 + Rust 本地核心服务 (`glmusic-core`)** 的双层架构：前端使用 Flutter 原生渲染，后端基于 **Rust + Axum 0.7** 与 **`ncm-api-rs v0.1.0`** 直接加密通信网易云服务器，**彻底摆脱对外部 Node.js 服务的依赖**。

### ✨ 核心特性

- 🪟 **无边框沉浸式桌面窗口**：通过 `window_manager` 隐藏系统原生标题栏，搭配自定义顶部控制栏（`TitleBar`，含历史导航、快捷搜索与窗口控制）及半透明全高侧边导航栏（`Sidebar`）。
- 🎨 **Obsidian Studio 视觉体系与 6 款动态主题**：内置「绯红流光 / 极光青岚 / 深海蔚蓝 / 森屿松烟 / 琥珀暮光 / 秘境紫韵」主题切换，搭配动态环境流光画布（`NightBokehBackground`）。
- 💊 **悬浮液态玻璃播放控制台 (`PlayerBar`)**：支持音质切换、播放模式、音量调节与点击歌手/专辑跳转详情页；配套实时可拖拽排序的播放队列抽屉（`QueueDrawer`）。
- 🎤 **全屏沉浸式歌词 (`LyricsOverlay`)**：支持动态歌词同步滚动、点击定位跳转以及交互式译文对照体验。
- 🧭 **完整音乐浏览与个人曲库**：涵盖首页推荐、每日推荐、歌单广场、排行榜与浏览、播客电台、全局搜索、歌单/专辑/歌手详情，以及本地持久化收藏与播放历史。
- 🔓 **VIP 试听限制自动换源与解灰 (`unblock.rs`)**：内置翻唱 / 伴奏 / Remix / DJ / 片段等负向词过滤与歌手、时长精准校验，自动匹配完整音源。
- 📱 **网易云官方二维码扫码登录**：支持扫码登录并在本地持久化存储会话 Cookie、播放历史与收藏数据。

---

## 🏗️ 架构设计与目录结构

应用启动时，Flutter 客户端通过 `RustCoreService` 自动探测并拉起同目录或开发构建目录中的 `glmusic-core` 可执行文件，默认监听 `http://127.0.0.1:19980/api/*`（端口被占用时自动回退可用端口）提供本地 RESTful API 与持久化能力。

```text
glMusic-flutter/
├── glmusic_flutter/                # Flutter 桌面端工程
│   ├── lib/
│   │   ├── main.dart               # 应用入口、窗口初始化、全局快捷键与主框架
│   │   ├── models/                 # 数据模型 (music.dart) 与主题设计令牌 (app_theme.dart)
│   │   ├── providers/              # 状态管理 (player_provider.dart, theme_provider.dart)
│   │   ├── services/               # Rust 核心进程通信 (rust_core_service.dart) 与音频服务 (audio_service.dart)
│   │   ├── components/             # 共享组件 (TitleBar, Sidebar, PlayerBar, LyricsOverlay, QueueDrawer 等)
│   │   └── views/                  # 功能页面 (首页、每日推荐、歌单广场、浏览、电台、搜索、详情、历史、收藏)
│   └── rust/                       # Rust 本地后端核心 (glmusic-core)
│       ├── Cargo.toml              # 依赖配置：axum 0.7, tokio, reqwest, ncm-api-rs 0.1.0
│       └── src/
│           ├── main.rs             # Axum HTTP 服务与路由分发 (127.0.0.1:19980)
│           ├── ncm.rs              # 基于 ncm-api-rs 的网易云接口封装与本地持久化
│           └── unblock.rs          # VIP 试听破解、负向词过滤与精确匹配引擎
├── .github/workflows/
│   └── release-flutter.yml         # GitHub Actions Windows & Linux 自动编译与发布工作流
└── docs/
    ├── logo.png                    # 应用图标
    └── glmusic_screenshot.jpg      # 桌面端界面预览图
```

---

## 🚀 编译与构建

### 方式一：GitHub Actions 自动打包 (Windows & Linux)

仓库内置了 `.github/workflows/release-flutter.yml`：
- 推送代码到 `glMusic-flutter` 分支（或手动触发 `workflow_dispatch`），CI 会自动并行构建 Windows 与 Linux 客户端并上传构建产物。
- 推送 `flutter-*` 版本标签（例如 `git tag flutter-v1.0.0 && git push origin flutter-v1.0.0`）时，会自动创建 GitHub Release 并附带：
  - **Windows (x64)**：`glmusic-flutter-windows-x64-setup.exe` 安装包与 `glmusic-flutter-windows-x64.zip` 便携包（内含 `glmusic-core.exe` 与 MSVC 运行时 DLL）
  - **Linux (x64 / amd64)**：`glmusic-flutter-linux-amd64.deb` 安装包与 `glmusic-flutter-linux-x64.tar.gz` 便携包（内含 `glmusic-core`）

---

### 方式二：本地开发与构建 (Windows / macOS / Linux)

#### 环境要求：
- [Flutter SDK](https://docs.flutter.dev/get-started/install)（Stable，需启用对应桌面平台支持）
- [Rust 工具链](https://www.rust-lang.org/tools/install)（Windows 需配合 Visual Studio Build Tools C++ 桌面开发组件）

#### 1. 编译 Rust 核心服务 (`glmusic-core`)
```bash
cd glmusic_flutter/rust
cargo build --release
```

#### 2. 开发调试运行
```bash
cd glmusic_flutter
flutter pub get

# Windows
flutter run -d windows

# macOS
flutter run -d macos

# Linux
flutter run -d linux
```
> 注：开发模式下 `RustCoreService` 会自动查找 `rust/target/release/` 或 `rust/target/debug/` 下的 `glmusic-core` 进程并启动；也可手动在 `glmusic_flutter/rust` 目录运行 `cargo run --release` 作为外部守护进程调试。

#### 3. Windows Release 独立打包
```powershell
# 1. 构建 Rust 核心
cd glmusic_flutter/rust
cargo build --release

# 2. 构建 Flutter Windows Release
cd ..
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release

# 3. 将 glmusic-core.exe 复制到 Flutter Release 输出目录 (glmusic.exe 同级目录)
copy rust\target\release\glmusic-core.exe build\windows\x64\runner\Release\
```

---

## ⌨️ 快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| <kbd>Space</kbd> | 播放 / 暂停 |
| <kbd>Ctrl / Cmd</kbd> + <kbd>K</kbd> | 跳转至搜索页 |
| <kbd>Ctrl / Cmd</kbd> + <kbd>→</kbd> | 下一首 |
| <kbd>Ctrl / Cmd</kbd> + <kbd>←</kbd> | 上一首 |
| <kbd>Ctrl / Cmd</kbd> + <kbd>↑</kbd> | 增加音量 (+5%) |
| <kbd>Ctrl / Cmd</kbd> + <kbd>↓</kbd> | 降低音量 (-5%) |
| <kbd>Ctrl / Cmd</kbd> + <kbd>L</kbd> | 打开 / 关闭全屏歌词 |
| <kbd>Esc</kbd> | 关闭全屏歌词或播放队列抽屉 |

---

## 📄 开源许可

本项目遵循 MIT License。  
网易云音乐 API 底层由 [ncm-api-rs](https://crates.io/crates/ncm-api-rs) 提供支持。  
音乐版权归网易云音乐及各唱片公司所有，本项目仅供交流学习使用。
