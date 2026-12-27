package com.golove.glmusic

import android.app.Application
import android.content.Context
import com.golove.glmusic.data.local.GlMusicDatabase
import com.golove.glmusic.data.prefs.AppPreferences
import com.golove.glmusic.data.repository.LibraryRepository
import com.golove.glmusic.network.NCMClient
import com.golove.glmusic.network.NCMService
import com.golove.glmusic.network.UnblockManager
import com.golove.glmusic.player.PlayerController
import com.golove.glmusic.widget.WidgetStateStore

class AppContainer(context: Context) {
    private val appContext = context.applicationContext

    val preferences: AppPreferences by lazy {
        AppPreferences(appContext)
    }

    val database: GlMusicDatabase by lazy {
        GlMusicDatabase.getInstance(appContext)
    }

    val ncmClient: NCMClient by lazy {
        NCMClient(preferences = preferences)
    }

    val unblockManager: UnblockManager by lazy {
        UnblockManager()
    }

    val ncmService: NCMService by lazy {
        NCMService(
            client = ncmClient,
            preferences = preferences,
            unblockManager = unblockManager
        )
    }

    val libraryRepository: LibraryRepository by lazy {
        LibraryRepository(
            context = appContext,
            database = database,
            preferences = preferences,
            ncmService = ncmService
        )
    }

    val widgetStateStore: WidgetStateStore by lazy {
        WidgetStateStore(
            context = appContext,
            httpClient = ncmClient.httpClient
        )
    }

    val playerController: PlayerController by lazy {
        PlayerController(
            context = appContext,
            ncmService = ncmService,
            libraryRepository = libraryRepository,
            preferences = preferences,
            widgetStateStore = widgetStateStore
        )
    }
}

class GlMusicApplication : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this)
    }
}
