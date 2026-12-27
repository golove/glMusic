package com.golove.glmusic.widget

import android.content.Context
import androidx.glance.GlanceId
import androidx.glance.action.ActionParameters
import androidx.glance.appwidget.action.ActionCallback
import com.golove.glmusic.GlMusicApplication

object WidgetActions {
    val QUEUE_INDEX_KEY = ActionParameters.Key<Int>("queue_index")
}

class TogglePlayPauseAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        val playerController = (context.applicationContext as GlMusicApplication).container.playerController
        playerController.ensureServiceConnected()
        playerController.togglePlayPause()
        playerController.refreshWidget()
    }
}

class SkipNextAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        val playerController = (context.applicationContext as GlMusicApplication).container.playerController
        playerController.ensureServiceConnected()
        playerController.playNext()
        playerController.refreshWidget()
    }
}

class SkipPreviousAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        val playerController = (context.applicationContext as GlMusicApplication).container.playerController
        playerController.ensureServiceConnected()
        playerController.playPrevious()
        playerController.refreshWidget()
    }
}

class JumpToQueueIndexAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        val queueIndex = parameters[WidgetActions.QUEUE_INDEX_KEY] ?: return
        val playerController = (context.applicationContext as GlMusicApplication).container.playerController
        playerController.ensureServiceConnected()
        playerController.playAtQueueIndex(queueIndex)
        playerController.refreshWidget()
    }
}
