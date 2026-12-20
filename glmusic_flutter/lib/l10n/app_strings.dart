/// App-wide UI strings (Chinese / English).
///
/// LanguageProvider owns the current AppLanguage and keeps
/// AppStrings.current in sync, so code without a BuildContext
/// (models, providers, enum labels) can read the same strings via the
/// top-level S getter. Widgets additionally `watch` the provider in
/// `build`, so toggling the language rebuilds the whole UI instantly.
///
/// NetEase data (song / artist / album / user playlist names, lyrics,
/// search keywords) is never translated — only app chrome lives here.
enum AppLanguage {
  zh('zh'),
  en('en');

  final String code;
  const AppLanguage(this.code);

  static AppLanguage? fromCode(String? code) {
    for (final lang in AppLanguage.values) {
      if (lang.code == code) return lang;
    }
    return null;
  }
}

class AppStrings {
  final AppLanguage language;
  const AppStrings(this.language);

  bool get isEn => language == AppLanguage.en;

  String _t(String zh, String en) => isEn ? en : zh;

  /// The strings for the currently selected language. Kept in sync by
  /// LanguageProvider; defaults to Chinese before it loads.
  static AppStrings current = const AppStrings(AppLanguage.zh);

  static void setCurrent(AppLanguage language) {
    current = AppStrings(language);
  }

  // ---- Language switch ----
  /// Label shown on the sidebar language button: the language you
  /// switch *to* (EN in Chinese UI, 中 in English UI).
  String get languageButtonLabel => _t('EN', '中');
  String get switchLanguageTooltip => _t('切换到英文', '切换到中文');

  // ---- Navigation / sections ----
  String get discover => _t('探索发现', 'Discover');
  String get listenNow => _t('现在就听', 'Listen Now');
  String get dailyRecommend => _t('每日推荐', 'Daily Picks');
  String get personalFm => _t('私人 FM', 'Personal FM');
  String get playlistSquare => _t('歌单广场', 'Playlists');
  String get browseCharts => _t('发现榜单', 'Charts');
  String get radio => _t('广播电台', 'Radio');
  String get search => _t('搜索', 'Search');
  String get myLibrary => _t('我的资料库', 'Library');
  String get likedMusic => _t('我喜欢的音乐', 'Liked Songs');
  String get playHistory => _t('播放历史', 'History');
  String get artists => _t('歌手', 'Artists');
  String get albums => _t('专辑', 'Albums');
  String get songs => _t('歌曲', 'Songs');
  String artistsCount(int n) => _t('共 $n 位歌手', '$n Artists');
  String albumsCount(int n) => _t('共 $n 张专辑', '$n Albums');
  String get noArtistsYet => _t('暂无歌手', 'No artists yet');
  String get noAlbumsYet => _t('暂无专辑', 'No albums yet');
  String get libraryEmptyHint =>
      _t('喜欢、播放或下载歌曲后会出现在这里', 'Like, play or download songs and they will appear here');
  String get localAndDownloads => _t('本地与下载', 'Downloads');
  String get sourceSettings => _t('音源设置', 'Sources');
  String get sourceSettingsTitle => _t('音源与试听设置', 'Sources & Trial');
  String get sourceSettingsSubtitle => _t('当歌曲受限仅返回 30s 试听时，按顺序尝试已启用音源，且不会缓存试听片段', 'When a song is trial-only, enabled sources are tried in order');
  String get autoUnblock => _t('自动换源匹配', 'Auto source matching');
  String get autoUnblockHint => _t('检测到 VIP 试听或空链接时自动按歌名、歌手与 ID 匹配可用音源', 'Match another source by title, artist and ID on trial or empty links');
  String get sourceQueue => _t('音源优先级队列', 'Source priority queue');
  String get importJsScript => _t('导入 JS 脚本', 'Import JS');
  String get addServiceAddress => _t('添加服务地址', 'Add service');
  String get sourceBuiltin => _t('内置', 'Built-in');
  String get streamCache => _t('在线流媒体缓存', 'Stream cache');
  String get streamCacheHint => _t('若之前播放曾缓存过 30s 试听片段，登录 VIP 或更换音源后建议清理一次', 'Clear once after logging in or changing sources if trials were cached');
  String get clearAudioCache => _t('清空音频缓存', 'Clear cache');
  String get restoreDefaults => _t('恢复默认', 'Restore defaults');
  String get sourceNameHint => _t('名称（可选）', 'Name (optional)');
  String get serviceUrlHint => _t('服务地址，如 https://example.com/api.php', 'Service URL, e.g. https://example.com/api.php');
  String get jsScriptUrlHint => _t('JS 脚本地址，如 https://…/source.js', 'JS script URL, e.g. https://…/source.js');
  String get confirm => _t('确定', 'OK');
  String get customPlaylists => _t('自建歌单', 'My Playlists');
  String get createdPlaylists => _t('创建的歌单', 'Created Playlists');
  String get savedPlaylists => _t('收藏的歌单', 'Saved Playlists');
  String get newPlaylist => _t('新建歌单', 'New Playlist');
  String get deletePlaylist => _t('删除歌单', 'Delete Playlist');
  String get playlist => _t('歌单', 'Playlist');
  String get album => _t('专辑', 'Album');
  String get artist => _t('艺人', 'Artist');

  // ---- Account / login ----
  String get neteaseMusic => _t('网易云音乐', 'NetEase Music');
  String get neteaseUser => _t('网易云音乐用户', 'NetEase Music User');
  String get logOut => _t('退出登录', 'Log Out');
  String get logInNetease => _t('登录网易云', 'Log In');
  String get syncPlaylistsAndLikes =>
      _t('同步歌单与收藏', 'Sync playlists & likes');
  String get qrLoginTitle => _t('扫码登录网易云音乐', 'Log in with NetEase Music');
  String get qrLoginSubtitle =>
      _t('登录后同步你的每日推荐与喜欢歌单', 'Sync your daily picks and liked playlists');
  String get refreshQrCode => _t('刷新二维码', 'Refresh QR Code');
  String get qrGenerating => _t('正在生成安全二维码...', 'Generating secure QR code...');
  String get qrScanHint =>
      _t('请使用网易云音乐 App 扫码登录', 'Scan with the NetEase Music app to log in');
  String get qrGenerateFailed =>
      _t('二维码生成失败，请点击刷新', 'Failed to generate QR code. Tap to refresh.');
  String get qrExpired => _t('二维码已过期，点击刷新重试', 'QR code expired. Tap to refresh.');
  String get qrScanned => _t('已扫码，请在手机上点击确认', 'Scanned. Confirm on your phone.');
  String get qrSyncing => _t('登录成功，正在同步资料...', 'Logged in. Syncing your library...');
  String get qrSyncFailed => _t(
      '登录成功但资料同步失败，请刷新重试', 'Logged in, but sync failed. Please refresh.');

  // ---- Common actions ----
  String get cancel => _t('取消', 'Cancel');
  String get create => _t('创建', 'Create');
  String get save => _t('保存', 'Save');
  String get edit => _t('编辑', 'Edit');
  String get retry => _t('重试', 'Retry');
  String get reload => _t('重新加载', 'Reload');
  String get clear => _t('清空', 'Clear');
  String get remove => _t('移除', 'Remove');
  String get reset => _t('重置', 'Reset');
  String get play => _t('播放', 'Play');
  String get pause => _t('暂停', 'Pause');
  String get playAll => _t('播放全部', 'Play All');
  String get shufflePlay => _t('随机播放', 'Shuffle');
  String get downloadAll => _t('全部下载', 'Download All');
  String downloadAllStarted(int count) =>
      _t('开始下载 $count 首歌曲', 'Downloading $count songs');
  String downloadAllDone(int ok, int total) =>
      _t('下载完成 $ok/$total 首', 'Downloaded $ok of $total songs');
  String get backToHome => _t('返回首页', 'Back to Home');
  String get viewMore => _t('查看更多', 'View More');
  String get like => _t('喜欢', 'Like');
  String get unlike => _t('取消喜欢', 'Unlike');
  String get likeThisSong => _t('喜欢这首歌', 'Like this song');

  // ---- Create / edit playlist ----
  String get playlistName => _t('歌单名称', 'Playlist name');
  String get playlistNameHint =>
      _t('例如：我的最爱、深夜专注...', 'e.g. My Favorites, Late Night Focus...');
  String get playlistDescriptionOptional =>
      _t('歌单描述 (可选)', 'Description (optional)');
  String get playlistDescription => _t('歌单描述', 'Description');
  String get playlistDescriptionHint =>
      _t('简要描述歌单氛围', 'Briefly describe the mood');
  String get editPlaylistInfo => _t('编辑歌单信息', 'Edit Playlist');
  String get playlistNotFound =>
      _t('歌单不存在或已被删除', 'Playlist not found or deleted');
  String get playlistEmpty => _t('歌单还是空的', 'This playlist is empty');
  String get playlistEmptyHint => _t(
      '在任意歌曲右键菜单中点击「添加到自建歌单」即可收藏至此',
      'Right-click any song and choose “Add to My Playlist” to save it here');
  String customPlaylistSongCount(int count) => _t(
      '自建歌单  ·  共 $count 首歌曲', 'My Playlist  ·  $count songs');

  // ---- Theme picker ----
  String themeTooltip(String label) =>
      _t('切换主题氛围 · $label', 'Theme · $label');
  String get personalizeTheme => _t('个性化主题', 'Theme');
  String get personalizeThemeHint => _t(
      '为应用选择一套清新色调，实时同步至全站操作与流光背景',
      'Pick a color mood — it applies across the app and ambient background');

  // ---- Title bar / search ----
  String get titleSearchHint =>
      _t('搜索音乐、歌手、专辑...', 'Search music, artists, albums...');
  String get searchHint =>
      _t('搜索歌曲、歌手、专辑或歌单...', 'Search songs, artists, albums or playlists...');
  String get recentSearches => _t('最近搜索', 'Recent Searches');
  String get trendingSearches => _t('大家都在搜', 'Trending');
  String get tabSongs => _t('单曲', 'Songs');
  String get tabPlaylists => _t('歌单', 'Playlists');
  String get tabAlbums => _t('专辑', 'Albums');
  String get tabArtists => _t('歌手', 'Artists');
  String get noMatchingSongs => _t('未找到匹配歌曲', 'No matching songs');
  String get noMatchingPlaylists => _t('未找到匹配歌单', 'No matching playlists');
  String get noMatchingAlbums => _t('未找到匹配专辑', 'No matching albums');
  String get noMatchingArtists => _t('未找到匹配歌手', 'No matching artists');
  String get filterHint =>
      _t('筛选列表中的歌曲、歌手或专辑...', 'Filter songs, artists or albums...');

  // ---- Song list ----
  String get columnSong => _t('歌曲', 'Title');
  String get columnArtist => _t('歌手', 'Artist');
  String get columnAlbum => _t('专辑', 'Album');
  String get columnDuration => _t('时长', 'Time');
  String get noMatchingSongsInList => _t('没有找到匹配的歌曲', 'No matching songs');
  String get moreOptions => _t('更多选项', 'More options');
  String get playNow => _t('立即播放', 'Play Now');
  String get playNext => _t('下一首播放', 'Play Next');
  String get addToQueue => _t('加入待播清单', 'Add to Queue');
  String addToPlaylistNamed(String name) =>
      _t('添加到「$name」', 'Add to “$name”');
  String get removeFromThisPlaylist =>
      _t('从本歌单移除', 'Remove from this playlist');
  String get viewArtist => _t('查看艺人', 'View Artist');
  String get viewAlbum => _t('查看专辑', 'View Album');
  String get copySongInfo => _t('复制歌曲信息', 'Copy Song Info');
  String get addedToCustomPlaylist =>
      _t('已添加到自建歌单', 'Added to your playlist');
  String get alreadyInPlaylist =>
      _t('歌曲已在该歌单中', 'Already in this playlist');

  // ---- Player bar ----
  String get previousTrack => _t('上一首 (⌘←)', 'Previous (⌘←)');
  String get nextTrack => _t('下一首 (⌘→)', 'Next (⌘→)');
  String get playShortcut => _t('播放 (Space)', 'Play (Space)');
  String get pauseShortcut => _t('暂停 (Space)', 'Pause (Space)');
  String get nothingPlaying =>
      _t('未在播放 · 挑选一首喜欢的旋律吧', 'Nothing playing · pick a song you love');
  String get immersiveLyrics => _t('沉浸歌词 (⌘L)', 'Lyrics (⌘L)');
  String get queueAndHistory => _t('待播清单与历史', 'Queue & History');
  String get mute => _t('静音', 'Mute');
  String get unmute => _t('取消静音', 'Unmute');

  // ---- Sleep timer ----
  String get sleepTimer => _t('睡眠定时器', 'Sleep Timer');
  String sleepTimerRunning(String remaining) =>
      _t('睡眠定时器运行中: $remaining', 'Sleep timer: $remaining');
  String cancelTimer(String remaining) =>
      _t('关闭定时器 ($remaining)', 'Cancel timer ($remaining)');
  String stopAfterMinutes(int minutes) =>
      _t('$minutes 分钟后停止', 'Stop in $minutes min');
  String get stopAfterCurrentSong => _t('播完当前歌曲停止', 'Stop after this song');
  String get stopAfterCurrentSongLong =>
      _t('播完当前歌曲后停止', 'Stops after this song');
  String get thisSongBadge => _t('本曲', 'Song');

  // ---- Queue drawer ----
  String queueTab(int count) => _t('待播 ($count)', 'Queue ($count)');
  String historyTab(int count) => _t('历史 ($count)', 'History ($count)');
  String get queueEmpty => _t('待播清单为空', 'Queue is empty');
  String get queueEmptyHint =>
      _t('点播任意歌曲即可加入清单', 'Play any song to add it here');
  String get noPlayHistory => _t('暂无播放历史', 'No listening history');
  String get noPlayHistoryHint =>
      _t('最近听过的歌曲会显示在这里', 'Songs you play will show up here');
  String get viewAllHistory => _t('查看全部播放历史', 'View Full History');

  // ---- Lyrics ----
  String get exitLyrics => _t('退出沉浸歌词 (Esc)', 'Exit lyrics (Esc)');
  String get lyricsStyle => _t('歌词显示样式', 'Lyrics Style');
  String get translationBadge => _t('译', 'EN');
  String get toggleTranslation => _t('切换双语翻译', 'Toggle translation');
  String get instrumentalOrNoLyrics =>
      _t('纯音乐或暂无歌词，静心聆听', 'Instrumental or no lyrics — just listen');
  String get backToNowPlaying => _t('回到正在播放', 'Back to now playing');
  String get textAlignment => _t('文本对齐', 'Alignment');
  String get fontSize => _t('字号大小', 'Font Size');
  String get animationMode => _t('动效模式', 'Animation');
  String get karaokeTimelineMatched =>
      _t('已匹配官方毫秒级逐字时间轴', 'Official word-by-word timing matched');
  String get standardLyricsRendering =>
      _t('当前歌曲使用标准歌词平滑渲染', 'Standard smooth lyrics rendering');
  String get timingOffset => _t('时间轴微调', 'Timing Offset');
  String get advance50ms => _t('提前 50ms', 'Advance 50ms');
  String get delay50ms => _t('延后 50ms', 'Delay 50ms');
  String get depthBlur => _t('景深虚焦效果', 'Depth Blur');
  String get depthBlurHint =>
      _t('非当前行自然对比度衰减', 'Fade lines away from the current one');
  String get showTranslation => _t('显示外语翻译', 'Show Translation');
  String get showTranslationHint => _t('双语对照显示', 'Bilingual lyrics');
  String get fluidBackground => _t('动态流光背景', 'Fluid Background');
  String get fluidBackgroundHint =>
      _t('封面调色板流体呼吸漫游', 'Ambient colors from the cover art');
  String get timingExact => _t('精准同步 (0ms)', 'In sync (0ms)');
  String timingDelayed(int ms) => _t('延后 +${ms}ms', 'Delayed +${ms}ms');
  String timingAdvanced(int ms) => _t('提前 ${ms}ms', 'Advanced ${ms}ms');

  // ---- Audio quality ----
  String get trial30s => _t('试听 30s', '30s Trial');
  String get lossless => _t('无损', 'Lossless');
  String get audioQualityTooltip =>
      _t('点击查看音频详细规格与切换音质', 'Audio specs & quality');
  String get hiResLossless => _t('Hi-Res 高解析度无损', 'Hi-Res Lossless');
  String get cdLossless => _t('CD 级纯净无损', 'CD-Quality Lossless');
  String get compressedAudio => _t('高保真压缩音频', 'High-Fidelity Compressed');
  String get specCodec => _t('音频编码格式', 'Codec');
  String get specSampleRate => _t('声音采样率', 'Sample Rate');
  String get specBitDepth => _t('量化位深', 'Bit Depth');
  String get specBitrate => _t('实时码率', 'Bitrate');
  String get specFileSize => _t('音频文件大小', 'File Size');
  String get trialNotice => _t(
      '当前仅获取到 30s 试听片段，可登录 VIP 账号或自动换源获取完整音源。',
      'Only a 30s trial is available. Log in with VIP or let auto-source find the full track.');
  String get hiResNotice => _t(
      'Hi-Res 音轨保留完整母带动态与空气感，建议搭配高解析设备聆听。',
      'Hi-Res keeps the full master dynamics — best with high-resolution gear.');
  String get losslessNotice => _t(
      '无损 FLAC 完整还原录音室原始声效，无听觉信息丢失。',
      'Lossless FLAC reproduces the studio sound with no audible loss.');
  String get compressedNotice => _t(
      '兼顾极速缓冲与清晰听感，适合日常流畅聆听。',
      'Fast buffering with clear sound for everyday listening.');
  String get qualitySettings => _t('音质档位设置', 'Audio Quality');

  // ---- Home ----
  String greeting(int hour) {
    if (hour < 6) return _t('夜深了', 'Up late');
    if (hour < 11) return _t('上午好', 'Good morning');
    if (hour < 14) return _t('中午好', 'Good afternoon');
    if (hour < 18) return _t('下午好', 'Good afternoon');
    return _t('晚上好', 'Good evening');
  }

  String weekdayName(int weekday) {
    const zh = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final i = (weekday - 1).clamp(0, 6);
    return isEn ? en[i] : zh[i];
  }

  String todaySubtitle(DateTime now) => _t(
        '${now.month}月${now.day}日 ${weekdayName(now.weekday)} · 为你臻选高解析音乐',
        '${monthName(now.month)} ${now.day} ${weekdayName(now.weekday)} · Hi-res picks for you',
      );

  String monthName(int month) {
    const zh = [
      '一月', '二月', '三月', '四月', '五月', '六月',
      '七月', '八月', '九月', '十月', '十一月', '十二月',
    ];
    const en = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final i = (month - 1).clamp(0, 11);
    return isEn ? en[i] : zh[i];
  }

  String get coreServiceUnavailable =>
      _t('无法连接到音乐核心服务', 'Can’t reach the music core service');
  String get coreServiceHint => _t(
      '请确认 glmusic-core 正在运行或检查网络连接',
      'Make sure glmusic-core is running, or check your connection');
  String get recommendedPlaylists => _t('推荐歌单', 'Recommended Playlists');
  String get recommendedPlaylistsHint => _t('精选口碑收藏', 'Well-loved collections');
  String get newSongs => _t('新歌速递', 'New Releases');
  String get newSongsHint => _t('即刻聆听新声', 'Fresh sounds, right now');
  String get dailyTasteHint =>
      _t('根据你的音乐品味定制 · 每天 06:00 更新', 'Made for your taste · Updates daily at 06:00');
  String playNewSongsCount(int count) => _t(
      '一键连播 $count 首精选新曲', 'Play $count fresh picks in a row');
  String get exploreChartsAndNew =>
      _t('探索全站热门榜单与新作', 'Explore charts and new releases');

  // ---- Daily recommend ----
  String get dailyLoadFailed => _t('每日推荐加载失败', 'Failed to load Daily Picks');
  String get dailyLoginHint => _t(
      '登录后可获取个性化每日 30 首推荐', 'Log in for 30 personalized picks every day');
  String get dailySongsTitle => _t('每日歌曲推荐', 'Daily Song Picks');
  String get dailyGeneratedHint => _t(
      '根据你的音乐口味生成 · 每天 06:00 更新',
      'Generated from your taste · Updates daily at 06:00');
  String get noDailySongs => _t('暂无每日推荐曲目', 'No daily picks yet');
  String get dailyEmptyHint => _t(
      '点击左下角登录网易云账号即可同步每日推荐',
      'Log in to NetEase at the bottom left to sync your daily picks');

  // ---- Personal FM ----
  String get fmSubtitle =>
      _t('根据你的喜好持续探索无限音乐流 · 永不停止', 'An endless stream tuned to your taste');
  String get fmLoginToStart =>
      _t('在侧栏登录网易云账号后即可开启', 'Log in to NetEase in the sidebar to start');
  String get fmErrorHint =>
      _t('网络或登录状态异常时会出现在这里', 'Network or login issues will show up here');
  String get fmTrashed =>
      _t('已移至垃圾桶，将减少此类推荐', 'Trashed — fewer songs like this');
  String get fmPicking => _t('正在为你挑选私人 FM…', 'Picking your Personal FM…');
  String get fmHeroSubtitle => _t(
      '随时随地根据你的音乐口味，为你探索下一首心动旋律',
      'Your next favorite song, tuned to your taste, anytime');
  String get fmStartNow => _t('立即开启私人 FM', 'Start Personal FM');
  String get fmDislikeTooltip =>
      _t('不喜欢并从私人 FM 移除（不再推荐）', 'Dislike & remove from Personal FM');
  String get fmPreviousTooltip => _t('上一首 / 重新播放', 'Previous / Replay');
  String get nextSong => _t('下一首', 'Next');
  String fmUpNext(String name, String artist, int queuedAhead) => _t(
        '下一首：$name · $artist（已排队 $queuedAhead 首，自动续拉）',
        'Up next: $name · $artist ($queuedAhead queued, auto-refilling)',
      );
  String get fmRefilling => _t('正在为你续拉下一批…', 'Refilling your stream…');
  String get fmRefillFailed =>
      _t('私人 FM 续拉失败，已停止', 'Personal FM refill failed and stopped');
  String get fmLoginRequired =>
      _t('私人 FM 需要登录后使用', 'Personal FM requires login');
  String get fmLoadFailed =>
      _t('私人 FM 拉取失败，请稍后重试', 'Failed to load Personal FM. Try again later.');

  // ---- Browse / charts ----
  String get browseSubtitle => _t(
      '实时追踪热门排行、最新发行专辑与人气音乐人',
      'Charts, new albums and trending artists, live');
  String get tabCharts => _t('排行榜', 'Charts');
  String get tabNewAlbums => _t('新碟上架', 'New Albums');
  String get tabTopArtists => _t('热门歌手', 'Top Artists');
  String get browseLoadFailed => _t('发现内容加载失败', 'Failed to load Discover');
  String get officialCharts => _t('官方权威榜', 'Official Charts');
  String get globalCharts => _t('全球媒体榜', 'Global Charts');
  String get noNewAlbums => _t('暂无新碟数据', 'No new albums yet');
  String get noTopArtists => _t('暂无热门歌手数据', 'No top artists yet');

  // ---- Playlist square / radio ----
  String get playlistSquareLoadFailed =>
      _t('歌单广场加载失败', 'Failed to load Playlists');
  String get radioLoadFailed => _t('电台频道加载失败', 'Failed to load Radio');
  String get radioSubtitle =>
      _t('播客、声景与精选声音频道', 'Podcasts, soundscapes and curated channels');
  String get featuredRadio => _t('精选推荐电台', 'Featured Stations');
  String get radioStation => _t('电台', 'Station');

  /// Display label for a NetEase playlist category. The category value
  /// itself stays Chinese because it is sent to the NetEase API.
  String playlistCategoryLabel(String category) {
    if (!isEn) return category;
    switch (category) {
      case '全部':
        return 'All';
      case '华语':
        return 'Mandarin';
      case '流行':
        return 'Pop';
      case '摇滚':
        return 'Rock';
      case '民谣':
        return 'Folk';
      case '电子':
        return 'Electronic';
      case '轻音乐':
        return 'Easy Listening';
      case '欧美':
        return 'Western';
      case '说唱':
        return 'Hip-Hop';
      default:
        return category;
    }
  }

  // ---- Detail pages ----
  String get albumDetail => _t('专辑详情', 'Album');
  String get albumLoadFailed => _t('专辑详情加载失败', 'Failed to load album');
  String get artistDetail => _t('艺人详情', 'Artist');
  String get artistLoadFailed => _t('艺人详情加载失败', 'Failed to load artist');
  String get playlistDetail => _t('歌单详情', 'Playlist');
  String get playlistLoadFailed => _t('歌单详情加载失败', 'Failed to load playlist');
  String songCountTotal(int count) => _t('共 $count 首歌', '$count songs');
  String playlistSongCount(int count) => _t('共 $count 首歌曲', '$count songs');
  String releaseDate(DateTime date) => _t(
        '${date.year}年${date.month}月${date.day}日 发行',
        'Released ${monthName(date.month)} ${date.day}, ${date.year}',
      );
  String artistStats(int songs, int albums) => _t(
        '单曲 $songs 首  ·  专辑 $albums 张',
        '$songs songs  ·  $albums albums',
      );
  String get playTopSongs => _t('播放热门单曲', 'Play Top Songs');
  String get hotSongs => _t('热门歌曲', 'Top Songs');
  String get allAlbums => _t('所有专辑', 'Albums');

  // ---- Favorites / history ----
  String favoritesCount(int count) =>
      _t('共收藏 $count 首曲目', '$count liked songs');
  String get noLikedSongs => _t('暂无喜欢音乐', 'No liked songs yet');
  String get noLikedSongsHint =>
      _t('点击歌曲右侧的爱心即可收藏到此处', 'Tap the heart on a song to save it here');
  String get noMatchingLikedSongs =>
      _t('没有找到匹配的喜欢歌曲', 'No matching liked songs');
  String historyCount(int count) =>
      _t('最近聆听过的 $count 首音乐', '$count recently played songs');
  String get clearHistory => _t('清空历史', 'Clear History');
  String get historyEmptyHint =>
      _t('去首页或排行榜发现几首好歌吧', 'Find something good on Home or Charts');
  String get noMatchingHistory =>
      _t('没有找到匹配的历史记录', 'No matching history');

  // ---- Downloads ----
  String downloadsStats(int count, String size) => _t(
        '下载歌曲 $count 首 · $size · 离线可听',
        '$count downloaded · $size · available offline',
      );
  String get noDownloads => _t('暂无下载歌曲', 'No downloads yet');
  String get noDownloadsHint => _t(
        '右键任意歌曲，或点歌曲右侧的 ···，选择「下载」即可离线收听',
        'Right-click a song, or tap ···, and choose Download to listen offline',
      );
  String get noMatchingDownloads =>
      _t('没有找到匹配的下载歌曲', 'No matching downloads');
  String get downloadSong => _t('下载', 'Download');
  String get downloaded => _t('已下载', 'Downloaded');
  String get downloading => _t('下载中', 'Downloading');
  String downloadStarted(String name) =>
      _t('开始下载《$name》', 'Downloading “$name”');
  String downloadDone(String name) =>
      _t('《$name》下载完成', '“$name” downloaded');
  String downloadFailed(String name) => _t(
        '《$name》下载失败，未找到完整音源',
        'Failed to download “$name”; no full source found',
      );
  String get deleteDownload => _t('删除下载', 'Delete Download');
  String deleteDownloadConfirm(String name) => _t(
        '删除《$name》的下载文件？歌曲本身不会受影响。',
        'Delete the downloaded file for “$name”? The song itself is not affected.',
      );

  // ---- Models / fallbacks ----
  String get unknownArtist => _t('未知歌手', 'Unknown Artist');
  String get unknownAlbum => _t('未知专辑', 'Unknown Album');
  String get unknownSong => _t('未知歌曲', 'Unknown Song');
  String get unknown => _t('未知', 'Unknown');
  String get featuredPlaylist => _t('精选歌单', 'Featured Playlist');
  String get recommended => _t('推荐', 'Recommended');

  // ---- Playback errors ----
  String trialOnlyError(String songName) => _t(
        '《$songName》仅有试听片段，未找到完整音源',
        '“$songName” is trial-only; no full source found',
      );
  String noSourceSkipError(String songName) => _t(
        '《$songName》暂无可用音源，自动跳到下一首',
        'No source for “$songName”; skipping to the next song',
      );
  String noSourceError(String songName) => _t(
        '《$songName》暂无可用音源或因版权受限无法播放',
        '“$songName” has no available source or is copyright-restricted',
      );

  // ---- Enum labels ----
  String get alignLeft => _t('居左', 'Left');
  String get alignCenter => _t('居中', 'Center');
  String get fontSizeStandard => _t('标准', 'Standard');
  String get fontSizeLarge => _t('放大', 'Large');
  String get fontSizeHuge => _t('巨幕', 'Huge');
  String get karaokeEffect => _t('逐字动效', 'Karaoke');
  String get spotlightEffect => _t('聚光灯', 'Spotlight');
  String get qualityStandard => _t('标准', 'Standard');
  String get qualityStandardSubtitle =>
      _t('128K · 极速缓冲清晰音质', '128K · Fast, clear streaming');
  String get qualityVeryHigh => _t('极高', 'Very High');
  String get qualityVeryHighSubtitle =>
      _t('320K · 高品质压缩音频', '320K · High-quality compressed');
  String get qualityLosslessSubtitle =>
      _t('FLAC · CD 级纯净无损', 'FLAC · CD-quality lossless');
  String get qualityHiResSubtitle =>
      _t('24bit / 96kHz 高解析度母带', '24bit / 96kHz hi-res master');
  String get repeatOff => _t('顺序播放', 'Play in Order');
  String get repeatAll => _t('列表循环', 'Repeat All');
  String get repeatOne => _t('单曲循环', 'Repeat One');

  // ---- Counts ----
  String playCount(int count) {
    if (isEn) {
      if (count >= 1000000) {
        return '${(count / 1000000).toStringAsFixed(1)}M';
      }
      if (count >= 1000) {
        return '${(count / 1000).toStringAsFixed(1)}K';
      }
      return count.toString();
    }
    if (count >= 100000000) {
      return '${(count / 100000000).toStringAsFixed(1)}亿';
    }
    if (count >= 10000) {
      return '${(count / 10000).toStringAsFixed(0)}万';
    }
    return count.toString();
  }
}

/// Shorthand for the current language's strings, for code that has no
/// BuildContext handy. Widgets still watch LanguageProvider so they
/// rebuild (and re-read S) the moment the language changes.
AppStrings get S => AppStrings.current;
