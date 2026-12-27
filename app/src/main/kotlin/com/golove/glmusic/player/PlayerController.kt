package com.golove.glmusic.player

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.golove.glmusic.data.prefs.AppPreferences
import com.golove.glmusic.data.repository.LibraryRepository
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.ParsedLyrics
import com.golove.glmusic.model.PlaybackMode
import com.golove.glmusic.model.SoundQuality
import com.golove.glmusic.network.NCMService
import com.golove.glmusic.widget.GlMusicWidget
import com.golove.glmusic.widget.WidgetSnapshot
import com.golove.glmusic.widget.WidgetStateStore
import androidx.glance.appwidget.updateAll
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChangedBy
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import kotlin.coroutines.resume
import kotlin.random.Random

data class PlayerUiState(
    val currentSong: NCMSong? = null,
    val queue: List<NCMSong> = emptyList(),
    val currentIndex: Int = -1,
    val isPlaying: Boolean = false,
    val isBuffering: Boolean = false,
    val currentTimeSec: Double = 0.0,
    val durationSec: Double = 0.0,
    val playbackMode: PlaybackMode = PlaybackMode.REPEAT_ALL,
    val playSourceLabel: String? = null,
    val isUnblocked: Boolean = false,
    val isLocalSource: Boolean = false,
    val isFreeTrial: Boolean = false,
    val lyrics: ParsedLyrics? = null,
    val activeLyricIndex: Int? = null,
    val errorMessage: String? = null,
    val soundQuality: SoundQuality = SoundQuality.EXHIGH
)

class PlayerController(
    private val context: Context,
    private val ncmService: NCMService,
    private val libraryRepository: LibraryRepository,
    private val preferences: AppPreferences,
    private val widgetStateStore: WidgetStateStore = WidgetStateStore(context)
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _uiState = MutableStateFlow(PlayerUiState())
    val uiState: StateFlow<PlayerUiState> = _uiState.asStateFlow()

    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var mediaController: MediaController? = null

    private var loadJob: Job? = null
    private var lyricJob: Job? = null
    private var tickerJob: Job? = null
    private var widgetCoverJob: Job? = null

    private var cachedCoverSongId: Long? = null
    private var cachedCoverPath: String? = null
    private var lastSyncedSongId: Long? = null

    private val shuffleHistory = ArrayDeque<Int>()
    private val shuffleUpcoming = ArrayDeque<Int>()
    private var fallbackRetrySongId: Long? = null

    init {
        scope.launch {
            val savedMode = preferences.playbackModeFlow.first()
            val savedQuality = preferences.soundQualityFlow.first()
            _uiState.update { it.copy(playbackMode = savedMode, soundQuality = savedQuality) }
        }
        connectToService()
        startTicker()
        observeWidgetState()
    }

    private fun connectToService() {
        val token = SessionToken(context, ComponentName(context, PlaybackService::class.java))
        val future = MediaController.Builder(context, token).buildAsync()
        controllerFuture = future
        future.addListener({
            val controller = runCatching { future.get() }.getOrNull() ?: return@addListener
            mediaController = controller
            controller.addListener(playerListener)
            syncStateFromPlayer(controller)
        }, ContextCompat.getMainExecutor(context))
    }

    private fun ensureController(): MediaController? {
        if (mediaController == null) {
            val future = controllerFuture
            if (future != null && future.isDone) {
                mediaController = runCatching { future.get() }.getOrNull()?.also {
                    it.addListener(playerListener)
                }
            }
        }
        return mediaController
    }

    private val playerListener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            _uiState.update { it.copy(isPlaying = isPlaying) }
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            val controller = mediaController
            when (playbackState) {
                Player.STATE_BUFFERING -> {
                    _uiState.update { it.copy(isBuffering = true) }
                }

                Player.STATE_READY -> {
                    val durMs = controller?.duration ?: 0L
                    _uiState.update { state ->
                        val resolvedDur = if (durMs > 0L) durMs / 1000.0 else state.durationSec
                        state.copy(isBuffering = false, durationSec = resolvedDur)
                    }
                }

                Player.STATE_ENDED -> {
                    _uiState.update { it.copy(isBuffering = false, isPlaying = false) }
                    handleTrackEnded()
                }

                Player.STATE_IDLE -> {
                    _uiState.update { it.copy(isBuffering = false) }
                }
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            val state = _uiState.value
            val song = state.currentSong
            if (song != null &&
                !state.isLocalSource &&
                state.isUnblocked &&
                fallbackRetrySongId != song.id
            ) {
                fallbackRetrySongId = song.id
                ncmService.invalidatePlayUrlCache(song.id)
                startPlayback(state.currentIndex, overrideQuality = SoundQuality.STANDARD)
                return
            }
            _uiState.update {
                it.copy(
                    isPlaying = false,
                    isBuffering = false,
                    errorMessage = "播放出错: ${error.localizedMessage ?: error.errorCodeName}"
                )
            }
        }
    }

    private fun startTicker() {
        tickerJob?.cancel()
        tickerJob = scope.launch {
            while (isActive) {
                val controller = mediaController
                if (controller != null && controller.playbackState != Player.STATE_IDLE) {
                    val posSec = (controller.currentPosition.coerceAtLeast(0L)) / 1000.0
                    val durMs = controller.duration
                    val durSec = if (durMs > 0L) durMs / 1000.0 else _uiState.value.durationSec
                    val lyrics = _uiState.value.lyrics
                    val activeIdx = lyrics?.activeLineIndex(posSec)
                    _uiState.update {
                        it.copy(
                            currentTimeSec = posSec,
                            durationSec = durSec,
                            isPlaying = controller.isPlaying,
                            activeLyricIndex = activeIdx
                        )
                    }
                }
                delay(250L)
            }
        }
    }

    // MARK: - Public Controls

    fun playSong(song: NCMSong, queue: List<NCMSong>? = null) {
        scope.launch {
            val currentQueue = _uiState.value.queue
            val currentIdx = _uiState.value.currentIndex

            if (!queue.isNullOrEmpty()) {
                val idx = queue.indexOfFirst { it.id == song.id }
                if (idx >= 0) {
                    if (currentQueue == queue && currentIdx == idx && mediaController?.currentMediaItem != null) {
                        togglePlayPause()
                        return@launch
                    }
                    shuffleHistory.clear()
                    shuffleUpcoming.clear()
                    _uiState.update { it.copy(queue = queue) }
                    refreshShuffleUpcoming(anchorIndex = idx, queueSize = queue.size, reset = true)
                    startPlayback(idx)
                    return@launch
                }
            }

            val existingIdx = currentQueue.indexOfFirst { it.id == song.id }
            if (existingIdx >= 0) {
                if (currentIdx == existingIdx && mediaController?.currentMediaItem != null) {
                    togglePlayPause()
                    return@launch
                }
                startPlayback(existingIdx)
                return@launch
            }

            shuffleHistory.clear()
            shuffleUpcoming.clear()
            val singleQueue = listOf(song)
            _uiState.update { it.copy(queue = singleQueue) }
            startPlayback(0)
        }
    }

    fun playQueue(songs: List<NCMSong>, startIndex: Int = 0) {
        if (songs.isEmpty()) return
        scope.launch {
            shuffleHistory.clear()
            shuffleUpcoming.clear()
            val safeIndex = startIndex.coerceIn(0, songs.lastIndex)
            _uiState.update { it.copy(queue = songs) }
            refreshShuffleUpcoming(anchorIndex = safeIndex, queueSize = songs.size, reset = true)
            startPlayback(safeIndex)
        }
    }

    fun togglePlayPause() {
        scope.launch {
            val controller = ensureController()
            if (controller == null || controller.currentMediaItem == null) {
                val idx = _uiState.value.currentIndex
                if (idx in _uiState.value.queue.indices) {
                    startPlayback(idx)
                }
                return@launch
            }
            if (controller.isPlaying) {
                controller.pause()
                _uiState.update { it.copy(isPlaying = false, isBuffering = false) }
            } else {
                controller.play()
                _uiState.update { it.copy(isPlaying = true) }
            }
        }
    }

    fun seekTo(seconds: Double) {
        scope.launch {
            val controller = ensureController() ?: return@launch
            val upper = _uiState.value.durationSec.takeIf { it > 0.0 } ?: seconds
            val clamped = seconds.coerceIn(0.0, upper)
            controller.seekTo((clamped * 1000.0).toLong())
            _uiState.update { state ->
                state.copy(
                    currentTimeSec = clamped,
                    activeLyricIndex = state.lyrics?.activeLineIndex(clamped)
                )
            }
        }
    }

    fun playNext() {
        scope.launch {
            val state = _uiState.value
            val queue = state.queue
            val idx = state.currentIndex
            if (queue.isEmpty() || idx !in queue.indices) return@launch

            val nextIdx: Int? = when (state.playbackMode) {
                PlaybackMode.REPEAT_ALL -> {
                    if (idx + 1 < queue.size) idx + 1 else if (queue.size > 1) 0 else 0
                }

                PlaybackMode.REPEAT_ONE -> {
                    if (idx + 1 < queue.size) idx + 1 else idx
                }

                PlaybackMode.SHUFFLE -> {
                    if (queue.size == 1) {
                        0
                    } else {
                        val upcoming = shuffleUpcoming.firstOrNull()?.takeIf { it in queue.indices && it != idx }
                        upcoming ?: queue.indices.filter { it != idx }.randomOrNull()
                    }
                }
            }

            if (nextIdx != null) {
                if (nextIdx != idx) {
                    shuffleHistory.addLast(idx)
                    while (shuffleHistory.size > 50) shuffleHistory.removeFirst()
                }
                startPlayback(nextIdx)
            }
        }
    }

    fun playPrevious(restartIfPastThreshold: Boolean = true) {
        scope.launch {
            val state = _uiState.value
            val queue = state.queue
            val idx = state.currentIndex
            if (queue.isEmpty() || idx !in queue.indices) return@launch

            if (restartIfPastThreshold && state.currentTimeSec > 4.0 && mediaController?.currentMediaItem != null) {
                seekTo(0.0)
                return@launch
            }

            val prevIdx: Int? = when {
                state.playbackMode == PlaybackMode.SHUFFLE -> {
                    val lastHist = if (shuffleHistory.isNotEmpty()) shuffleHistory.removeLast() else null
                    if (lastHist != null && lastHist in queue.indices && lastHist != idx) {
                        lastHist
                    } else if (queue.size > 1) {
                        (idx - 1 + queue.size) % queue.size
                    } else {
                        0
                    }
                }

                idx > 0 -> idx - 1
                state.playbackMode == PlaybackMode.REPEAT_ALL && queue.size > 1 -> queue.size - 1
                else -> 0
            }

            if (prevIdx != null) {
                startPlayback(prevIdx)
            }
        }
    }

    fun cyclePlaybackMode() {
        scope.launch {
            val nextMode = _uiState.value.playbackMode.next()
            _uiState.update { it.copy(playbackMode = nextMode) }
            preferences.setPlaybackMode(nextMode)
            refreshShuffleUpcoming(
                anchorIndex = _uiState.value.currentIndex,
                queueSize = _uiState.value.queue.size,
                reset = true
            )
        }
    }

    fun setSoundQuality(quality: SoundQuality) {
        scope.launch {
            _uiState.update { it.copy(soundQuality = quality) }
            preferences.setSoundQuality(quality)
        }
    }

    fun removeFromQueue(index: Int) {
        scope.launch {
            val state = _uiState.value
            val queue = state.queue.toMutableList()
            if (index !in queue.indices) return@launch

            val wasCurrent = index == state.currentIndex
            queue.removeAt(index)

            val updatedHistory = shuffleHistory.mapNotNull { h ->
                when {
                    h == index -> null
                    h > index -> h - 1
                    else -> h
                }
            }
            shuffleHistory.clear()
            shuffleHistory.addAll(updatedHistory)
            shuffleUpcoming.clear()

            if (queue.isEmpty()) {
                loadJob?.cancel()
                lyricJob?.cancel()
                mediaController?.stop()
                mediaController?.clearMediaItems()
                _uiState.update {
                    it.copy(
                        currentSong = null,
                        queue = emptyList(),
                        currentIndex = -1,
                        isPlaying = false,
                        isBuffering = false,
                        currentTimeSec = 0.0,
                        durationSec = 0.0,
                        playSourceLabel = null,
                        isUnblocked = false,
                        isLocalSource = false,
                        isFreeTrial = false,
                        lyrics = null,
                        activeLyricIndex = null
                    )
                }
                return@launch
            }

            _uiState.update { it.copy(queue = queue) }
            if (wasCurrent) {
                val nextIdx = index.coerceAtMost(queue.lastIndex)
                startPlayback(nextIdx)
            } else if (index < state.currentIndex) {
                _uiState.update { it.copy(currentIndex = state.currentIndex - 1) }
            }
        }
    }

    fun clearError() {
        _uiState.update { it.copy(errorMessage = null) }
    }

    fun playAtQueueIndex(index: Int) {
        scope.launch {
            val queue = _uiState.value.queue
            if (index !in queue.indices) return@launch
            if (index == _uiState.value.currentIndex && mediaController?.currentMediaItem != null) {
                togglePlayPause()
                return@launch
            }
            startPlayback(index)
        }
    }

    suspend fun ensureServiceConnected() {
        if (ensureController() != null) return
        val future = controllerFuture ?: run {
            connectToService()
            controllerFuture
        } ?: return

        if (!future.isDone) {
            withTimeoutOrNull(2500L) {
                suspendCancellableCoroutine { continuation ->
                    future.addListener(
                        {
                            if (continuation.isActive) {
                                continuation.resume(Unit)
                            }
                        },
                        ContextCompat.getMainExecutor(context)
                    )
                }
            }
        }
        ensureController()
    }

    suspend fun refreshWidget() {
        val state = _uiState.value
        val coverPath = if (state.currentSong?.id == cachedCoverSongId) cachedCoverPath else null
        withContext(Dispatchers.IO) {
            runCatching {
                widgetStateStore.saveSnapshot(WidgetSnapshot.fromPlayerState(state, coverPath))
            }
        }
        updateWidgetsSafely()
    }

    private data class WidgetSyncKey(
        val songId: Long?,
        val isPlaying: Boolean,
        val sourceLabel: String?,
        val currentIndex: Int,
        val playbackMode: PlaybackMode,
        val queueIds: List<Long>
    )

    private fun observeWidgetState() {
        scope.launch {
            _uiState
                .map { state ->
                    WidgetSyncKey(
                        songId = state.currentSong?.id,
                        isPlaying = state.isPlaying,
                        sourceLabel = state.playSourceLabel,
                        currentIndex = state.currentIndex,
                        playbackMode = state.playbackMode,
                        queueIds = state.queue.map { it.id }
                    ) to state
                }
                .distinctUntilChangedBy { it.first }
                .collect { (_, state) ->
                    syncWidgetState(state)
                }
        }
    }

    private suspend fun syncWidgetState(state: PlayerUiState) {
        val song = state.currentSong
        if (song == null) {
            if (lastSyncedSongId != null || !widgetStateStore.hasSnapshot()) {
                widgetCoverJob?.cancel()
                cachedCoverSongId = null
                cachedCoverPath = null
                lastSyncedSongId = null
                withContext(Dispatchers.IO) {
                    runCatching {
                        widgetStateStore.clearCover()
                        widgetStateStore.saveSnapshot(WidgetSnapshot.fromPlayerState(state, null))
                    }
                }
                updateWidgetsSafely()
            }
            return
        }

        lastSyncedSongId = song.id
        if (cachedCoverSongId == song.id) {
            withContext(Dispatchers.IO) {
                runCatching {
                    widgetStateStore.saveSnapshot(WidgetSnapshot.fromPlayerState(state, cachedCoverPath))
                }
            }
            updateWidgetsSafely()
            return
        }

        widgetCoverJob?.cancel()
        cachedCoverSongId = null
        cachedCoverPath = null

        withContext(Dispatchers.IO) {
            runCatching {
                widgetStateStore.saveSnapshot(WidgetSnapshot.fromPlayerState(state, null))
            }
        }
        updateWidgetsSafely()

        widgetCoverJob = scope.launch {
            val resolvedCoverPath = runCatching {
                widgetStateStore.cacheCoverForSong(song)
            }.getOrNull()
            val latestState = _uiState.value
            if (latestState.currentSong?.id == song.id) {
                cachedCoverSongId = song.id
                cachedCoverPath = resolvedCoverPath
                withContext(Dispatchers.IO) {
                    runCatching {
                        widgetStateStore.saveSnapshot(
                            WidgetSnapshot.fromPlayerState(latestState, resolvedCoverPath)
                        )
                    }
                }
                updateWidgetsSafely()
            }
        }
    }

    private suspend fun updateWidgetsSafely() {
        runCatching {
            GlMusicWidget().updateAll(context)
        }
    }

    // MARK: - Internal Playback Resolution

    private fun startPlayback(
        index: Int,
        overrideQuality: SoundQuality? = null
    ) {
        val queue = _uiState.value.queue
        if (index !in queue.indices) return
        val song = queue[index]

        loadJob?.cancel()
        if (fallbackRetrySongId != song.id) {
            fallbackRetrySongId = null
        }

        refreshShuffleUpcoming(anchorIndex = index, queueSize = queue.size, reset = false)

        _uiState.update {
            it.copy(
                currentSong = song,
                currentIndex = index,
                isPlaying = false,
                isBuffering = true,
                currentTimeSec = 0.0,
                durationSec = song.durationMs / 1000.0,
                playSourceLabel = null,
                isUnblocked = false,
                isLocalSource = false,
                isFreeTrial = false,
                activeLyricIndex = null,
                errorMessage = null
            )
        }

        fetchLyricsForTrack(song)

        loadJob = scope.launch {
            try {
                val resolved = withContext(Dispatchers.IO) {
                    resolveMediaSource(song, overrideQuality ?: _uiState.value.soundQuality)
                }
                if (resolved == null) {
                    _uiState.update {
                        it.copy(
                            isBuffering = false,
                            isPlaying = false,
                            errorMessage = "暂无可播放链接（可登录网易云 VIP 或开启音源解锁）"
                        )
                    }
                    return@launch
                }

                _uiState.update {
                    it.copy(
                        playSourceLabel = resolved.sourceLabel,
                        isUnblocked = resolved.isUnblocked,
                        isLocalSource = resolved.isLocal,
                        isFreeTrial = resolved.isFreeTrial,
                        errorMessage = if (resolved.isFreeTrial) {
                            "当前为 VIP 试听片段，点击右上角可登录或配置解锁音源"
                        } else {
                            null
                        }
                    )
                }

                val controller = ensureController()
                if (controller == null) {
                    // Retry briefly once if MediaController is still connecting asynchronously
                    delay(200)
                }
                val activeController = ensureController() ?: run {
                    _uiState.update {
                        it.copy(isBuffering = false, errorMessage = "播放器服务尚未就绪")
                    }
                    return@launch
                }

                val mediaItem = buildMediaItem(song, resolved.uri)
                activeController.setMediaItem(mediaItem)
                activeController.prepare()
                activeController.play()
                _uiState.update { it.copy(isPlaying = true) }
            } catch (t: Throwable) {
                _uiState.update {
                    it.copy(
                        isPlaying = false,
                        isBuffering = false,
                        errorMessage = "播放失败: ${t.message ?: "未知错误"}"
                    )
                }
            }
        }
    }

    private data class ResolvedMedia(
        val uri: Uri,
        val sourceLabel: String?,
        val isUnblocked: Boolean,
        val isLocal: Boolean,
        val isFreeTrial: Boolean
    )

    private suspend fun resolveMediaSource(
        song: NCMSong,
        quality: SoundQuality
    ): ResolvedMedia? {
        // 1. Local file or content URI
        val localUriStr = song.localUri
        if (!localUriStr.isNullOrBlank()) {
            val uri = if (localUriStr.startsWith("content://") || localUriStr.startsWith("file://")) {
                Uri.parse(localUriStr)
            } else {
                val file = File(localUriStr)
                if (!file.exists()) return null
                Uri.fromFile(file)
            }
            return ResolvedMedia(
                uri = uri,
                sourceLabel = "本地音乐",
                isUnblocked = false,
                isLocal = true,
                isFreeTrial = false
            )
        }

        // 2. Downloaded offline audio file
        val onlineId = song.onlineSongId ?: song.id
        val downloadedPath = libraryRepository.getDownloadedFilePath(onlineId)
        if (downloadedPath != null) {
            return ResolvedMedia(
                uri = Uri.fromFile(File(downloadedPath)),
                sourceLabel = "本地已下载",
                isUnblocked = false,
                isLocal = true,
                isFreeTrial = false
            )
        }

        // 3. Online NCMService resolution (with UnblockManager fallback)
        val playInfo = ncmService.fetchSongPlayInfo(song, preferredQuality = quality) ?: return null
        val label = when {
            playInfo.isUnblocked -> "音源匹配 · ${playInfo.sourcePlatform ?: "第三方"}"
            playInfo.isFreeTrial -> {
                val secText = playInfo.freeTrialSeconds?.let { "${it}秒" } ?: "片段"
                "VIP 试听 ($secText)"
            }
            else -> quality.label
        }
        return ResolvedMedia(
            uri = Uri.parse(playInfo.url),
            sourceLabel = label,
            isUnblocked = playInfo.isUnblocked,
            isLocal = false,
            isFreeTrial = playInfo.isFreeTrial
        )
    }

    private fun buildMediaItem(song: NCMSong, uri: Uri): MediaItem {
        val artworkUriStr = song.artworkLargeUrl ?: song.coverUrl
        val metadataBuilder = MediaMetadata.Builder()
            .setTitle(song.name)
            .setArtist(song.artistsText)
            .setAlbumTitle(song.albumName.takeIf { it.isNotBlank() })
        if (!artworkUriStr.isNullOrBlank()) {
            metadataBuilder.setArtworkUri(Uri.parse(artworkUriStr))
        }
        return MediaItem.Builder()
            .setMediaId(song.id.toString())
            .setUri(uri)
            .setMediaMetadata(metadataBuilder.build())
            .build()
    }

    private fun fetchLyricsForTrack(song: NCMSong) {
        lyricJob?.cancel()
        _uiState.update { it.copy(lyrics = null, activeLyricIndex = null) }
        lyricJob = scope.launch {
            val parsed = withContext(Dispatchers.IO) {
                runCatching { ncmService.fetchLyricsForSong(song) }.getOrDefault(ParsedLyrics.EMPTY)
            }
            if (_uiState.value.currentSong?.id == song.id) {
                val currentSec = _uiState.value.currentTimeSec
                _uiState.update {
                    it.copy(
                        lyrics = parsed,
                        activeLyricIndex = parsed.activeLineIndex(currentSec)
                    )
                }
            }
        }
    }

    private fun handleTrackEnded() {
        val state = _uiState.value
        val queue = state.queue
        val idx = state.currentIndex
        if (queue.isEmpty() || idx !in queue.indices) return

        when (state.playbackMode) {
            PlaybackMode.REPEAT_ONE -> {
                seekTo(0.0)
                mediaController?.play()
                _uiState.update { it.copy(isPlaying = true) }
            }

            PlaybackMode.REPEAT_ALL, PlaybackMode.SHUFFLE -> {
                playNext()
            }
        }
    }

    private fun refreshShuffleUpcoming(anchorIndex: Int, queueSize: Int, reset: Boolean) {
        if (_uiState.value.playbackMode != PlaybackMode.SHUFFLE || queueSize <= 1 || anchorIndex !in 0 until queueSize) {
            shuffleUpcoming.clear()
            return
        }
        if (reset) {
            shuffleUpcoming.clear()
        } else if (shuffleUpcoming.firstOrNull() == anchorIndex) {
            shuffleUpcoming.removeFirst()
        } else {
            shuffleUpcoming.clear()
        }
        shuffleUpcoming.removeAll { it !in 0 until queueSize || it == anchorIndex }
        while (shuffleUpcoming.size < SHUFFLE_LOOKAHEAD) {
            val fresh = (0 until queueSize).filter { it != anchorIndex && it !in shuffleUpcoming }
            val fallback = (0 until queueSize).filter { it != anchorIndex && it != shuffleUpcoming.lastOrNull() }
            val pick = (if (fresh.isNotEmpty()) fresh else fallback).let { candidates ->
                if (candidates.isEmpty()) null else candidates[Random.nextInt(candidates.size)]
            } ?: break
            shuffleUpcoming.addLast(pick)
        }
    }

    private fun syncStateFromPlayer(controller: MediaController) {
        val durMs = controller.duration
        _uiState.update { state ->
            state.copy(
                isPlaying = controller.isPlaying,
                isBuffering = controller.playbackState == Player.STATE_BUFFERING,
                currentTimeSec = controller.currentPosition.coerceAtLeast(0L) / 1000.0,
                durationSec = if (durMs > 0L) durMs / 1000.0 else state.durationSec
            )
        }
    }

    companion object {
        private const val SHUFFLE_LOOKAHEAD = 5
    }
}
