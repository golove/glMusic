package com.golove.glmusic.data.prefs

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.golove.glmusic.model.CustomUnblockSourceConfig
import com.golove.glmusic.model.PlaybackMode
import com.golove.glmusic.model.SoundQuality
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "glmusic_prefs")

class AppPreferences(private val context: Context) {

    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    private object Keys {
        val AUTH_COOKIE = stringPreferencesKey("auth_cookie")
        val THEME_ID = stringPreferencesKey("theme_id")
        val APPEARANCE_MODE = stringPreferencesKey("appearance_mode")
        val SOUND_QUALITY = stringPreferencesKey("sound_quality")
        val PLAYBACK_MODE = stringPreferencesKey("playback_mode")
        val AUTO_UNBLOCK_ENABLED = booleanPreferencesKey("auto_unblock_enabled")
        val QLM_SOURCE_ENABLED = booleanPreferencesKey("qlm_source_enabled")
        val SMART_KUWO_ENABLED = booleanPreferencesKey("smart_kuwo_enabled")
        val GD_SOURCE_ENABLED = booleanPreferencesKey("gd_source_enabled")
        val CUSTOM_UNBLOCK_SOURCES_JSON = stringPreferencesKey("custom_unblock_sources_json")
        val SEARCH_HISTORY_JSON = stringPreferencesKey("search_history_json")
        val DOWNLOADED_SONG_MAP_JSON = stringPreferencesKey("downloaded_song_map_json")
    }

    val authCookieFlow: Flow<String> = context.dataStore.data.map { prefs ->
        prefs[Keys.AUTH_COOKIE] ?: ""
    }

    val themeIdFlow: Flow<String> = context.dataStore.data.map { prefs ->
        prefs[Keys.THEME_ID] ?: DEFAULT_THEME_ID
    }

    val appearanceModeFlow: Flow<String> = context.dataStore.data.map { prefs ->
        prefs[Keys.APPEARANCE_MODE] ?: DEFAULT_APPEARANCE_MODE
    }

    val soundQualityFlow: Flow<SoundQuality> = context.dataStore.data.map { prefs ->
        SoundQuality.fromRaw(prefs[Keys.SOUND_QUALITY])
    }

    val playbackModeFlow: Flow<PlaybackMode> = context.dataStore.data.map { prefs ->
        PlaybackMode.fromRaw(prefs[Keys.PLAYBACK_MODE])
    }

    val autoUnblockEnabledFlow: Flow<Boolean> = context.dataStore.data.map { prefs ->
        prefs[Keys.AUTO_UNBLOCK_ENABLED] ?: true
    }

    val qlmSourceEnabledFlow: Flow<Boolean> = context.dataStore.data.map { prefs ->
        prefs[Keys.QLM_SOURCE_ENABLED] ?: true
    }

    val smartKuwoEnabledFlow: Flow<Boolean> = context.dataStore.data.map { prefs ->
        prefs[Keys.SMART_KUWO_ENABLED] ?: true
    }

    val gdSourceEnabledFlow: Flow<Boolean> = context.dataStore.data.map { prefs ->
        prefs[Keys.GD_SOURCE_ENABLED] ?: true
    }

    val customUnblockSourcesJsonFlow: Flow<String> = context.dataStore.data.map { prefs ->
        prefs[Keys.CUSTOM_UNBLOCK_SOURCES_JSON] ?: "[]"
    }

    val customUnblockSourcesFlow: Flow<List<CustomUnblockSourceConfig>> =
        customUnblockSourcesJsonFlow.map { raw -> decodeCustomSources(raw) }

    val searchHistoryFlow: Flow<List<String>> = context.dataStore.data.map { prefs ->
        decodeSearchHistory(prefs[Keys.SEARCH_HISTORY_JSON] ?: "[]")
    }

    val downloadedSongMapJsonFlow: Flow<String> = context.dataStore.data.map { prefs ->
        prefs[Keys.DOWNLOADED_SONG_MAP_JSON] ?: "{}"
    }

    val downloadedSongMapFlow: Flow<Map<Long, String>> =
        downloadedSongMapJsonFlow.map { raw -> decodeDownloadedSongMap(raw) }

    suspend fun getAuthCookie(): String = authCookieFlow.first()

    suspend fun setAuthCookie(cookie: String) {
        context.dataStore.edit { it[Keys.AUTH_COOKIE] = cookie }
    }

    suspend fun clearAuthCookie() {
        context.dataStore.edit { it.remove(Keys.AUTH_COOKIE) }
    }

    suspend fun setThemeId(themeId: String) {
        context.dataStore.edit { it[Keys.THEME_ID] = themeId }
    }

    suspend fun setAppearanceMode(mode: String) {
        context.dataStore.edit { it[Keys.APPEARANCE_MODE] = mode }
    }

    suspend fun setSoundQuality(quality: SoundQuality) {
        context.dataStore.edit { it[Keys.SOUND_QUALITY] = quality.rawValue }
    }

    suspend fun setPlaybackMode(mode: PlaybackMode) {
        context.dataStore.edit { it[Keys.PLAYBACK_MODE] = mode.rawValue }
    }

    suspend fun setAutoUnblockEnabled(enabled: Boolean) {
        context.dataStore.edit { it[Keys.AUTO_UNBLOCK_ENABLED] = enabled }
    }

    suspend fun setQlmSourceEnabled(enabled: Boolean) {
        context.dataStore.edit { it[Keys.QLM_SOURCE_ENABLED] = enabled }
    }

    suspend fun setSmartKuwoEnabled(enabled: Boolean) {
        context.dataStore.edit { it[Keys.SMART_KUWO_ENABLED] = enabled }
    }

    suspend fun setGdSourceEnabled(enabled: Boolean) {
        context.dataStore.edit { it[Keys.GD_SOURCE_ENABLED] = enabled }
    }

    suspend fun setCustomUnblockSources(sources: List<CustomUnblockSourceConfig>) {
        val encoded = json.encodeToString(
            ListSerializer(CustomUnblockSourceConfig.serializer()),
            sources
        )
        context.dataStore.edit { it[Keys.CUSTOM_UNBLOCK_SOURCES_JSON] = encoded }
    }

    suspend fun addSearchHistory(query: String) {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return
        context.dataStore.edit { prefs ->
            val current = decodeSearchHistory(prefs[Keys.SEARCH_HISTORY_JSON] ?: "[]")
                .filterNot { it == trimmed }
            val updated = (listOf(trimmed) + current).take(MAX_SEARCH_HISTORY)
            prefs[Keys.SEARCH_HISTORY_JSON] = json.encodeToString(
                ListSerializer(String.serializer()),
                updated
            )
        }
    }

    suspend fun removeSearchHistory(query: String) {
        context.dataStore.edit { prefs ->
            val updated = decodeSearchHistory(prefs[Keys.SEARCH_HISTORY_JSON] ?: "[]")
                .filterNot { it == query }
            prefs[Keys.SEARCH_HISTORY_JSON] = json.encodeToString(
                ListSerializer(String.serializer()),
                updated
            )
        }
    }

    suspend fun clearSearchHistory() {
        context.dataStore.edit { it[Keys.SEARCH_HISTORY_JSON] = "[]" }
    }

    suspend fun setDownloadedSongMap(map: Map<Long, String>) {
        val encoded = json.encodeToString(
            MapSerializer(Long.serializer(), String.serializer()),
            map
        )
        context.dataStore.edit { it[Keys.DOWNLOADED_SONG_MAP_JSON] = encoded }
    }

    suspend fun getDownloadedSongMap(): Map<Long, String> = downloadedSongMapFlow.first()

    private fun decodeCustomSources(raw: String): List<CustomUnblockSourceConfig> = runCatching {
        json.decodeFromString(ListSerializer(CustomUnblockSourceConfig.serializer()), raw)
    }.getOrDefault(emptyList())

    private fun decodeSearchHistory(raw: String): List<String> = runCatching {
        json.decodeFromString(ListSerializer(String.serializer()), raw)
    }.getOrDefault(emptyList())

    private fun decodeDownloadedSongMap(raw: String): Map<Long, String> = runCatching {
        json.decodeFromString(MapSerializer(Long.serializer(), String.serializer()), raw)
    }.getOrDefault(emptyMap())

    companion object {
        const val DEFAULT_THEME_ID = "oceanMint"
        const val DEFAULT_APPEARANCE_MODE = "system"
        const val MAX_SEARCH_HISTORY = 12
    }
}
