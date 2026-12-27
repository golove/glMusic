package com.golove.glmusic

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import com.golove.glmusic.ui.GlMusicApp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = (application as GlMusicApplication).container
        setContent {
            var useDarkBackdrop by remember { mutableStateOf(false) }
            val view = LocalView.current
            if (!view.isInEditMode) {
                LaunchedEffect(useDarkBackdrop) {
                    val controller = WindowCompat.getInsetsController(window, view)
                    controller.isAppearanceLightStatusBars = !useDarkBackdrop
                    controller.isAppearanceLightNavigationBars = !useDarkBackdrop
                }
            }
            GlMusicApp(
                container = container,
                onSystemBarDarkContentChanged = { isDarkBackdrop ->
                    useDarkBackdrop = isDarkBackdrop
                }
            )
        }
    }
}
