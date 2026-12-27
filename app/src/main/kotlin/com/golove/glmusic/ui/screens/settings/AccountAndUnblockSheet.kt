package com.golove.glmusic.ui.screens.settings

import android.graphics.Bitmap
import android.graphics.Color as AndroidColor
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountCircle
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.automirrored.rounded.Logout
import androidx.compose.material.icons.rounded.QrCode2
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.CustomUnblockSourceConfig
import com.golove.glmusic.model.QRLoginStatus
import com.golove.glmusic.model.SoundQuality
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AccountAndUnblockSheet(
    container: AppContainer,
    syncedPlaylistCount: Int,
    onLoginSucceeded: () -> Unit,
    onDismiss: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()

    val profile by container.ncmService.accountProfile.collectAsStateWithLifecycle()
    val soundQuality by container.preferences.soundQualityFlow.collectAsStateWithLifecycle(SoundQuality.EXHIGH)
    val autoUnblock by container.preferences.autoUnblockEnabledFlow.collectAsStateWithLifecycle(true)
    val qlmSource by container.preferences.qlmSourceEnabledFlow.collectAsStateWithLifecycle(true)
    val smartKuwo by container.preferences.smartKuwoEnabledFlow.collectAsStateWithLifecycle(true)
    val gdSource by container.preferences.gdSourceEnabledFlow.collectAsStateWithLifecycle(true)
    val customSources by container.preferences.customUnblockSourcesFlow.collectAsStateWithLifecycle(emptyList())

    var qrKey by remember { mutableStateOf<String?>(null) }
    var qrBitmap by remember { mutableStateOf<ImageBitmap?>(null) }
    var qrStatusText by remember { mutableStateOf("正在生成二维码...") }
    var qrExpired by remember { mutableStateOf(false) }
    var qrLoading by remember { mutableStateOf(false) }
    var qrRefreshNonce by remember { mutableStateOf(0) }

    var showCookieFallback by remember { mutableStateOf(false) }
    var cookieInput by remember { mutableStateOf("") }
    var cookieError by remember { mutableStateOf<String?>(null) }
    var cookieSubmitting by remember { mutableStateOf(false) }

    var showAddSourceDialog by remember { mutableStateOf(false) }

    // Fetch QR key & generate bitmap when logged out
    LaunchedEffect(profile, qrRefreshNonce) {
        if (profile != null) {
            qrKey = null
            qrBitmap = null
            return@LaunchedEffect
        }
        qrLoading = true
        qrExpired = false
        qrStatusText = "正在获取网易云登录二维码..."
        runCatching {
            val key = container.ncmService.createQRLoginKey()
            val url = container.ncmService.buildQRLoginUrl(key)
            val bmp = withContext(Dispatchers.Default) {
                generateQrCodeBitmap(url, 520)
            }
            qrKey = key
            qrBitmap = bmp
            qrStatusText = "使用网易云音乐 App 扫码登录"
        }.onFailure { err ->
            qrKey = null
            qrBitmap = null
            qrExpired = true
            qrStatusText = "二维码生成失败：${err.message ?: "请检查网络"}"
        }
        qrLoading = false
    }

    // Poll QR login status every 2 seconds
    LaunchedEffect(qrKey, profile) {
        val activeKey = qrKey ?: return@LaunchedEffect
        if (profile != null) return@LaunchedEffect

        while (isActive) {
            delay(2000L)
            val status = runCatching { container.ncmService.checkQRLogin(activeKey) }.getOrNull()
            when (status) {
                QRLoginStatus.WaitingForScan -> {
                    qrStatusText = "请使用网易云音乐 App 扫描二维码"
                }
                is QRLoginStatus.WaitingForConfirm -> {
                    val nick = status.nickname?.takeIf { it.isNotBlank() } ?: "账号"
                    qrStatusText = "已扫码（$nick），请在手机上确认登录"
                }
                QRLoginStatus.Expired -> {
                    qrExpired = true
                    qrStatusText = "二维码已过期，请点击刷新"
                    break
                }
                is QRLoginStatus.Succeeded -> {
                    qrStatusText = "登录成功"
                    onLoginSucceeded()
                    break
                }
                null -> Unit
            }
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = palette.modalBackground,
        contentColor = palette.textPrimary
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Text(
                text = "账号与音源设置",
                color = palette.textPrimary,
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold
            )

            // Account Section
            FrostedCard(cornerRadius = 20.dp) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    val currentProfile = profile
                    if (currentProfile != null) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            ArtworkImage(
                                url = currentProfile.avatarUrl,
                                contentDescription = currentProfile.nickname,
                                modifier = Modifier.size(52.dp),
                                cornerRadius = 26.dp,
                                placeholderIcon = Icons.Rounded.AccountCircle
                            )
                            Column(modifier = Modifier.weight(1f)) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Text(
                                        text = currentProfile.nickname,
                                        color = palette.textPrimary,
                                        fontSize = 17.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    if (currentProfile.isVIP) {
                                        Box(
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(
                                                    Brush.horizontalGradient(
                                                        listOf(Color(0xFFFF5E62), Color(0xFFFF9966))
                                                    )
                                                )
                                                .padding(horizontal = 8.dp, vertical = 2.dp)
                                        ) {
                                            Text(
                                                text = "黑胶 VIP",
                                                color = Color.White,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold
                                            )
                                        }
                                    }
                                }
                                Spacer(modifier = Modifier.height(3.dp))
                                Text(
                                    text = "已同步歌单 $syncedPlaylistCount 个 · UID ${currentProfile.userId}",
                                    color = palette.textSecondary,
                                    fontSize = 12.5.sp
                                )
                            }
                        }

                        OutlinedButton(
                            onClick = {
                                scope.launch {
                                    container.ncmService.logout()
                                }
                            },
                            shape = CircleShape,
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Rounded.Logout,
                                contentDescription = null,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("退出网易云登录")
                        }
                    } else {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.QrCode2,
                                contentDescription = null,
                                tint = palette.accent,
                                modifier = Modifier.size(20.dp)
                            )
                            Text(
                                text = "网易云扫码登录",
                                color = palette.textPrimary,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                        }

                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 4.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(176.dp)
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(Color.White)
                                    .padding(10.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                val bmp = qrBitmap
                                when {
                                    qrLoading -> CircularProgressIndicator(color = palette.accent)
                                    bmp != null -> {
                                        Image(
                                            bitmap = bmp,
                                            contentDescription = "网易云登录二维码",
                                            modifier = Modifier.size(156.dp)
                                        )
                                        if (qrExpired) {
                                            Box(
                                                modifier = Modifier
                                                    .matchParentSize()
                                                    .background(Color.Black.copy(alpha = 0.65f))
                                                    .clickable { qrRefreshNonce++ },
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                                    Icon(
                                                        imageVector = Icons.Rounded.Refresh,
                                                        contentDescription = "刷新二维码",
                                                        tint = Color.White,
                                                        modifier = Modifier.size(28.dp)
                                                    )
                                                    Text(
                                                        text = "点击刷新",
                                                        color = Color.White,
                                                        fontSize = 12.sp,
                                                        fontWeight = FontWeight.Medium
                                                    )
                                                }
                                            }
                                        }
                                    }
                                    else -> {
                                        IconButton(onClick = { qrRefreshNonce++ }) {
                                            Icon(
                                                imageVector = Icons.Rounded.Refresh,
                                                contentDescription = "重试",
                                                tint = palette.accent
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = qrStatusText,
                                color = palette.textSecondary,
                                fontSize = 12.5.sp
                            )
                            if (!qrLoading) {
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = "刷新",
                                    color = palette.accent,
                                    fontSize = 12.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier = Modifier.clickable { qrRefreshNonce++ }
                                )
                            }
                        }

                        HorizontalDivider(color = palette.divider)

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { showCookieFallback = !showCookieFallback }
                                .padding(vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Key,
                                    contentDescription = null,
                                    tint = palette.textSecondary,
                                    modifier = Modifier.size(16.dp)
                                )
                                Text(
                                    text = "手动 Cookie 登录",
                                    color = palette.textSecondary,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium
                                )
                            }
                            Icon(
                                imageVector = if (showCookieFallback) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                                contentDescription = null,
                                tint = palette.textTertiary
                            )
                        }

                        AnimatedVisibility(visible = showCookieFallback) {
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedTextField(
                                    value = cookieInput,
                                    onValueChange = {
                                        cookieInput = it
                                        cookieError = null
                                    },
                                    label = { Text("粘贴 MUSIC_U=... 或完整 Cookie") },
                                    singleLine = false,
                                    maxLines = 3,
                                    modifier = Modifier.fillMaxWidth()
                                )
                                if (cookieError != null) {
                                    Text(
                                        text = cookieError.orEmpty(),
                                        color = Color(0xFFE03E47),
                                        fontSize = 12.sp
                                    )
                                }
                                Button(
                                    enabled = !cookieSubmitting && cookieInput.isNotBlank(),
                                    onClick = {
                                        scope.launch {
                                            cookieSubmitting = true
                                            cookieError = null
                                            runCatching {
                                                container.ncmService.loginWithCookieString(cookieInput)
                                            }.onSuccess {
                                                cookieInput = ""
                                                onLoginSucceeded()
                                            }.onFailure { err ->
                                                cookieError = err.message ?: "Cookie 登录失败"
                                            }
                                            cookieSubmitting = false
                                        }
                                    },
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = palette.accent,
                                        contentColor = Color.White
                                    ),
                                    shape = CircleShape,
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    if (cookieSubmitting) {
                                        CircularProgressIndicator(
                                            modifier = Modifier.size(16.dp),
                                            color = Color.White,
                                            strokeWidth = 2.dp
                                        )
                                    } else {
                                        Text("验证并登录")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Playback Quality Section
            FrostedCard(cornerRadius = 20.dp) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = "默认音质",
                        color = palette.textPrimary,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        SoundQuality.entries.forEach { quality ->
                            val selected = quality == soundQuality
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(if (selected) palette.accent else palette.chipBackground)
                                    .clickable {
                                        container.playerController.setSoundQuality(quality)
                                    }
                                    .padding(vertical = 9.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = quality.label,
                                    color = if (selected) Color.White else palette.textPrimary,
                                    fontSize = 12.5.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                                )
                            }
                        }
                    }
                }
            }

            // Unblock Section
            FrostedCard(cornerRadius = 20.dp) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = "智能音源解锁",
                        color = palette.textPrimary,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold
                    )

                    SettingToggleRow(
                        title = "自动解灰",
                        subtitle = "当遇 VIP / 版权受限歌曲时自动匹配可用音源",
                        checked = autoUnblock,
                        onCheckedChange = { enabled ->
                            scope.launch {
                                container.preferences.setAutoUnblockEnabled(enabled)
                                container.ncmService.clearUnblockCache()
                            }
                        }
                    )
                    HorizontalDivider(color = palette.divider)
                    SettingToggleRow(
                        title = "七零喵",
                        subtitle = "内置优先解灰通道（api.qlm.org.cn）",
                        checked = qlmSource,
                        enabled = autoUnblock,
                        onCheckedChange = { enabled ->
                            scope.launch {
                                container.preferences.setQlmSourceEnabled(enabled)
                                container.ncmService.clearUnblockCache()
                            }
                        }
                    )
                    HorizontalDivider(color = palette.divider)
                    SettingToggleRow(
                        title = "GD 音乐台",
                        subtitle = "内置高可用备选 HTTP 解析通道",
                        checked = gdSource,
                        enabled = autoUnblock,
                        onCheckedChange = { enabled ->
                            scope.launch {
                                container.preferences.setGdSourceEnabled(enabled)
                                container.ncmService.clearUnblockCache()
                            }
                        }
                    )
                    HorizontalDivider(color = palette.divider)
                    SettingToggleRow(
                        title = "酷我智能匹配",
                        subtitle = "备用通道：内置防翻唱与时长校验 + 网易云外链探测",
                        checked = smartKuwo,
                        enabled = autoUnblock,
                        onCheckedChange = { enabled ->
                            scope.launch {
                                container.preferences.setSmartKuwoEnabled(enabled)
                                container.ncmService.clearUnblockCache()
                            }
                        }
                    )

                    HorizontalDivider(color = palette.divider)

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Column {
                            Text(
                                text = "自定义 HTTP 音源",
                                color = palette.textPrimary,
                                fontSize = 14.5.sp,
                                fontWeight = FontWeight.Medium
                            )
                            Text(
                                text = "优先于内置音源按顺序尝试",
                                color = palette.textSecondary,
                                fontSize = 12.sp
                            )
                        }
                        TextButton(onClick = { showAddSourceDialog = true }) {
                            Icon(Icons.Rounded.Add, null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(3.dp))
                            Text("添加")
                        }
                    }

                    if (customSources.isEmpty()) {
                        Text(
                            text = "暂无自定义音源",
                            color = palette.textTertiary,
                            fontSize = 12.5.sp
                        )
                    } else {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            customSources.forEach { src ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(palette.chipBackground)
                                        .border(0.8.dp, palette.divider, RoundedCornerShape(12.dp))
                                        .padding(horizontal = 12.dp, vertical = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = src.name,
                                            color = palette.textPrimary,
                                            fontSize = 13.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            text = src.baseURL,
                                            color = palette.textSecondary,
                                            fontSize = 11.5.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                    Switch(
                                        checked = src.isEnabled,
                                        onCheckedChange = { checked ->
                                            scope.launch {
                                                val updated = customSources.map {
                                                    if (it.id == src.id) it.copy(isEnabled = checked) else it
                                                }
                                                container.preferences.setCustomUnblockSources(updated)
                                            }
                                        },
                                        colors = SwitchDefaults.colors(checkedTrackColor = palette.accent)
                                    )
                                    IconButton(
                                        onClick = {
                                            scope.launch {
                                                container.preferences.setCustomUnblockSources(
                                                    customSources.filterNot { it.id == src.id }
                                                )
                                            }
                                        }
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.DeleteOutline,
                                            contentDescription = "删除音源",
                                            tint = palette.textTertiary
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAddSourceDialog) {
        AddCustomUnblockSourceDialog(
            onAdd = { name, baseUrl, template ->
                scope.launch {
                    val next = customSources + CustomUnblockSourceConfig(
                        name = name,
                        baseURL = baseUrl,
                        urlTemplate = template.takeIf { it.isNotBlank() },
                        isEnabled = true
                    )
                    container.preferences.setCustomUnblockSources(next)
                    showAddSourceDialog = false
                }
            },
            onDismiss = { showAddSourceDialog = false }
        )
    }
}

@Composable
private fun SettingToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    enabled: Boolean = true,
    onCheckedChange: (Boolean) -> Unit
) {
    val palette = LocalGlThemePalette.current
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Column(modifier = Modifier.weight(1f).padding(end = 12.dp)) {
            Text(
                text = title,
                color = if (enabled) palette.textPrimary else palette.textTertiary,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.Medium
            )
            Text(
                text = subtitle,
                color = palette.textSecondary,
                fontSize = 12.sp
            )
        }
        Switch(
            checked = checked,
            enabled = enabled,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(checkedTrackColor = palette.accent)
        )
    }
}

@Composable
private fun AddCustomUnblockSourceDialog(
    onAdd: (name: String, baseUrl: String, template: String) -> Unit,
    onDismiss: () -> Unit
) {
    var name by remember { mutableStateOf("") }
    var baseUrl by remember { mutableStateOf("") }
    var template by remember { mutableStateOf("{baseURL}?types=url&id={id}&br={quality}") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("添加自定义 HTTP 音源") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("音源名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = baseUrl,
                    onValueChange = { baseUrl = it },
                    label = { Text("Base URL (https://...)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = template,
                    onValueChange = { template = it },
                    label = { Text("URL 模板（可选）") },
                    supportingText = { Text("支持占位符: {id}, {quality}, {br}, {baseURL}") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        },
        confirmButton = {
            TextButton(
                enabled = name.isNotBlank() && baseUrl.isNotBlank(),
                onClick = { onAdd(name.trim(), baseUrl.trim(), template.trim()) }
            ) {
                Text("保存")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("取消")
            }
        }
    )
}

private fun generateQrCodeBitmap(content: String, sizePx: Int): ImageBitmap? = runCatching {
    val hints = mapOf(
        EncodeHintType.MARGIN to 1,
        EncodeHintType.CHARACTER_SET to "UTF-8"
    )
    val bitMatrix = QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, sizePx, sizePx, hints)
    val pixels = IntArray(sizePx * sizePx)
    for (y in 0 until sizePx) {
        val rowOffset = y * sizePx
        for (x in 0 until sizePx) {
            pixels[rowOffset + x] = if (bitMatrix[x, y]) AndroidColor.BLACK else AndroidColor.WHITE
        }
    }
    Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888).apply {
        setPixels(pixels, 0, sizePx, 0, 0, sizePx, sizePx)
    }.asImageBitmap()
}.getOrNull()
