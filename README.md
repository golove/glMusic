# glMusic-android

glMusic 原生 Android 音乐客户端（支持 Android 13+ / API 33+，最低兼容 Android 10 / API 29），提供磨砂玻璃质感主题、网易云音乐发现与搜索、本地与离线曲库管理、逐字歌词同步、桌面小组件以及 GitHub Actions 自动构建。

## 核心特性

- **发现与搜索**：推荐歌单、排行榜、热门搜索与歌曲 / 歌单 / 专辑 / 歌手检索。
- **高品播放引擎**：基于 Media3 ExoPlayer 与 `MediaSessionService` 前台服务，支持多音质切换、音源解锁回退及本地/离线音频播放。
- **歌词与动效主题**：支持 LRC 与逐字 YRC 歌词解析同步，内置多种质感主题与深浅色模式。
- **桌面播控小组件**：基于 Jetpack Glance（`SizeMode.Responsive`）提供 Small / Medium / Large 三种自适应桌面小组件，支持专辑封面离线缓存、播放/暂停、切歌与「接下来播放」队列跳转。
- **本地曲库**：基于 Room 与 DataStore 持久化自建歌单、喜欢列表与下载缓存。

## 技术栈

- **语言**：Kotlin 2.1.20（JVM 17）
- **UI**：Jetpack Compose（Material 3）+ Jetpack Glance 1.1.1（AppWidget）
- **播放**：AndroidX Media3（ExoPlayer + MediaSession）
- **数据与网络**：Room + DataStore Preferences + OkHttp + Kotlinx Serialization + Coil

## 本地构建与测试

```bash
./gradlew testDebugUnitTest assembleDebug
```

构建产物位于：
`app/build/outputs/apk/debug/app-debug.apk`

## GitHub Actions 自动构建与 APK 下载

仓库配置了 `.github/workflows/android-build.yml`：

- 每次推送或 Pull Request 到 `glMusic-android` 分支时，自动运行单元测试并构建 Debug APK。
- 构建完成后可在 GitHub 仓库的 **Actions → Android CI Build → Artifacts** 中下载 `glMusic-android-debug-apk`（保留 30 天）。
- 推送 `android-v*` 标签（如 `android-v1.0.0`）时，会自动创建对应的 **GitHub Release** 并附带 `glMusic-android-debug.apk`。
