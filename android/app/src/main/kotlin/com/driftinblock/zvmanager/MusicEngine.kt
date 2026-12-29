package com.driftinblock.zvmanager

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import java.io.File

/**
 * 本地音乐播放引擎（零第三方依赖，基于系统 MediaPlayer）。
 *
 * 职责：扫描本机音频、播放控制、循环模式、播放状态推送，并接入系统原生
 * 媒体通道：
 * - MediaSession：向系统（控制中心媒体卡片、锁屏、蓝牙、耳机按键）暴露
 *   曲目信息、播放状态与上一首/暂停/下一首/拖动进度等控制；
 * - MediaStyle 通知 + 媒体播放前台服务：后台持续播放，通知栏/控制中心可直接切歌。
 *
 * 用 applicationContext，避免持有 Activity 造成泄漏；切页面/旋转/退到后台都不影响播放。
 */
class MusicEngine private constructor(private val context: Context) {

    /** 循环模式：0=顺序列表，1=单曲循环，2=随机。 */
    var loopMode: Int = LOOP_SEQUENCE

    private var player: MediaPlayer? = null
    private var tracks: MutableList<Track> = mutableListOf()
    private var currentIndex: Int = -1
    private var playbackTrack: Track? = null
    private var artwork: Bitmap? = null
    private var preparing: Boolean = false
    private var sessionActive: Boolean = false
    private var serviceRunning: Boolean = false

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ticker = object : Runnable {
        override fun run() {
            emitStatus()
            mainHandler.postDelayed(this, STATUS_INTERVAL_MS)
        }
    }
    private var ticking = false
    private var onStatus: ((Map<String, Any>) -> Unit)? = null

    private val notificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mediaSession: MediaSession = MediaSession(context, "ZVManagerMusic")

    private var hasAudioFocus: Boolean = false
    private var resumeOnFocusGain: Boolean = false
    private var audioFocusRequest: AudioFocusRequest? = null
    private var lastSessionState: Int = PlaybackState.STATE_NONE
    private var lastSessionUpdateAt: Long = 0L

    private val audioAttributes: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()

    data class Track(
        val id: Long,
        val title: String,
        val artist: String,
        val album: String,
        val durationMs: Long,
        val path: String,
    )

    companion object {
        const val LOOP_SEQUENCE = 0
        const val LOOP_SINGLE = 1
        const val LOOP_SHUFFLE = 2
        const val CHANNEL_ID = "zv_music_playback"
        private const val STATUS_INTERVAL_MS = 300L
        private const val SESSION_POSITION_INTERVAL_MS = 800L

        @Volatile
        private var instance: MusicEngine? = null

        /** 进程内单例：Activity 与播放服务共用同一个引擎与 MediaSession。 */
        fun get(context: Context): MusicEngine {
            val app = context.applicationContext
            return instance ?: synchronized(this) {
                instance ?: MusicEngine(app).also { instance = it }
            }
        }
    }

    private val noisyReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY && isPlaying) {
                pause()
            }
        }
    }

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> {
                hasAudioFocus = true
                runCatching { player?.setVolume(1f, 1f) }
                if (resumeOnFocusGain) {
                    resumeOnFocusGain = false
                    resume()
                }
            }
            AudioManager.AUDIOFOCUS_LOSS -> {
                resumeOnFocusGain = false
                if (isPlaying) pauseInternal(abandonFocus = true)
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                resumeOnFocusGain = isPlaying
                if (isPlaying) pauseInternal(abandonFocus = false)
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                runCatching { player?.setVolume(0.3f, 0.3f) }
            }
        }
    }

    private val sessionCallback = object : MediaSession.Callback() {
        override fun onPlay() = onSessionPlay()
        override fun onPause() = pause()
        override fun onStop() = stop()
        override fun onSkipToNext() {
            next()
        }
        override fun onSkipToPrevious() {
            prev()
        }
        override fun onSeekTo(pos: Long) {
            seek(pos.toInt())
        }
    }

    init {
        createNotificationChannel()
        mediaSession.setCallback(sessionCallback, mainHandler)
        mediaSession.setPlaybackToLocal(audioAttributes)
        mediaSession.setSessionActivity(contentPendingIntent())
        @Suppress("DEPRECATION")
        mediaSession.setFlags(
            MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or
                MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS
        )
        mediaSession.isActive = false
        ContextCompat.registerReceiver(
            context,
            noisyReceiver,
            IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "音乐播放",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "控制中心与锁屏的媒体播放控制"
            setShowBadge(false)
            enableVibration(false)
            setSound(null, null)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        notificationManager.createNotificationChannel(channel)
    }

    fun setStatusListener(listener: (Map<String, Any>) -> Unit) {
        onStatus = listener
    }

    /** 扫描本机音频文件，按标题排序，返回给 Flutter 的 Map 列表。 */
    fun scan(): List<Map<String, Any>> {
        val found = mutableListOf<Track>()
        val resolver: ContentResolver = context.contentResolver
        val uri: Uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATA,
        )
        // 只取音频文件、且时长 > 0（过滤铃声等碎片）
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} > 0"
        val cursor = try {
            resolver.query(uri, projection, selection, null, "${MediaStore.Audio.Media.TITLE} ASC")
        } catch (e: Exception) {
            null
        }
        cursor?.use { c ->
            val idxId = c.getColumnIndex(MediaStore.Audio.Media._ID)
            val idxTitle = c.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val idxArtist = c.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val idxAlbum = c.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val idxDuration = c.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val idxData = c.getColumnIndex(MediaStore.Audio.Media.DATA)
            while (c.moveToNext()) {
                val path = if (idxData >= 0) c.getString(idxData) else ""
                if (path.isBlank() || !File(path).exists()) continue
                val title = if (idxTitle >= 0) c.getString(idxTitle) else File(path).nameWithoutExtension
                found.add(
                    Track(
                        id = if (idxId >= 0) c.getLong(idxId) else 0L,
                        title = title.ifBlank { File(path).nameWithoutExtension },
                        artist = if (idxArtist >= 0) c.getString(idxArtist) else "",
                        album = if (idxAlbum >= 0) c.getString(idxAlbum) else "",
                        durationMs = if (idxDuration >= 0) c.getLong(idxDuration) else 0L,
                        path = path,
                    )
                )
            }
        }
        tracks = found
        // 扫描后重置播放列表指针（若当前曲目已不在列表则归零）
        if (currentIndex >= tracks.size) currentIndex = if (tracks.isEmpty()) -1 else 0
        return tracks.map { it.toMap() }
    }

    /** 播放指定索引；返回是否成功发起。 */
    fun playIndex(index: Int): Boolean {
        if (index !in tracks.indices) return false
        currentIndex = index
        return startTrack(tracks[index])
    }

    /** 按文件路径播放（用于外部传入）。 */
    fun playPath(path: String): Boolean {
        if (path.isBlank() || !File(path).exists()) return false
        val idx = tracks.indexOfFirst { it.path == path }
        if (idx >= 0) currentIndex = idx
        val track = if (idx >= 0) {
            tracks[idx]
        } else {
            Track(
                id = 0L,
                title = File(path).nameWithoutExtension,
                artist = "",
                album = "",
                durationMs = 0L,
                path = path,
            )
        }
        return startTrack(track)
    }

    private fun startTrack(track: Track): Boolean {
        releasePlayer()
        val mp = MediaPlayer()
        player = mp
        playbackTrack = track
        artwork = null
        preparing = true
        sessionActive = true
        mediaSession.isActive = true
        updateMetadata(track, null)
        updateSessionState(force = true)
        publishNotification()
        ensurePlaybackService()
        loadArtwork(track)
        try {
            mp.setAudioAttributes(audioAttributes)
            mp.setDataSource(track.path)
            mp.setOnPreparedListener { prepared ->
                if (prepared !== player) return@setOnPreparedListener
                preparing = false
                val realDuration = runCatching { prepared.duration.toLong() }.getOrDefault(0L)
                if (realDuration > 0 && track.durationMs <= 0) {
                    updateMetadata(track.copy(durationMs = realDuration), artwork)
                }
                requestAudioFocus()
                runCatching { prepared.start() }
                startTicker()
                updateSessionState(force = true)
                publishNotification()
                emitStatus()
            }
            mp.setOnCompletionListener { if (it === player) onTrackFinished() }
            mp.setOnErrorListener { _, _, _ ->
                preparing = false
                emitStatus()
                updateSessionState(force = true)
                publishNotification()
                true
            }
            mp.prepareAsync()
            return true
        } catch (e: Exception) {
            stop()
            return false
        }
    }

    fun pause() = pauseInternal(abandonFocus = true)

    private fun pauseInternal(abandonFocus: Boolean) {
        val mp = player ?: return
        if (mp.isPlaying) {
            runCatching { mp.pause() }
        }
        stopTicker()
        if (abandonFocus) {
            resumeOnFocusGain = false
            abandonAudioFocus()
        }
        updateSessionState(force = true)
        publishNotification()
        emitStatus()
    }

    fun resume() {
        val mp = player
        if (mp == null) {
            val idx = when {
                currentIndex in tracks.indices -> currentIndex
                tracks.isNotEmpty() -> 0
                else -> -1
            }
            if (idx >= 0) playIndex(idx)
            return
        }
        if (!mp.isPlaying) {
            requestAudioFocus()
            runCatching { mp.start() }
        }
        startTicker()
        updateSessionState(force = true)
        publishNotification()
        emitStatus()
    }

    fun toggle(): Boolean {
        val mp = player
        if (mp == null) {
            val idx = when {
                currentIndex in tracks.indices -> currentIndex
                tracks.isNotEmpty() -> 0
                else -> -1
            }
            if (idx < 0) return false
            playIndex(idx)
            return true
        }
        if (mp.isPlaying) pause() else resume()
        return mp.isPlaying
    }

    private fun onSessionPlay() {
        val mp = player
        if (mp == null) {
            val idx = when {
                currentIndex in tracks.indices -> currentIndex
                tracks.isNotEmpty() -> 0
                else -> -1
            }
            if (idx >= 0) playIndex(idx)
        } else {
            resume()
        }
    }

    val isPlaying: Boolean
        get() = runCatching { player?.isPlaying == true }.getOrDefault(false)

    /** MediaSession 是否处于激活状态（有曲目加载/暂停中），服务据此保持前台。 */
    val isSessionActive: Boolean
        get() = sessionActive

    fun seek(ms: Int) {
        val mp = player ?: return
        val duration = runCatching { mp.duration }.getOrDefault(0)
        val target = if (duration > 0) ms.coerceIn(0, duration) else ms.coerceAtLeast(0)
        runCatching { mp.seekTo(target) }
        updateSessionState(force = true)
        emitStatus()
    }

    fun stop() {
        releasePlayer()
        stopTicker()
        abandonAudioFocus()
        resumeOnFocusGain = false
        preparing = false
        sessionActive = false
        playbackTrack = null
        artwork = null
        mediaSession.isActive = false
        lastSessionState = PlaybackState.STATE_NONE
        mediaSession.setPlaybackState(
            PlaybackState.Builder()
                .setState(PlaybackState.STATE_NONE, 0L, 0f)
                .build()
        )
        notificationManager.cancel(MusicPlaybackService.NOTIFICATION_ID)
        emitStatus()
        serviceRunning = false
        MusicPlaybackService.stop(context)
    }

    fun next(): Boolean {
        if (tracks.isEmpty()) return false
        if (loopMode == LOOP_SHUFFLE) {
            if (tracks.size == 1) return playIndex(0)
            var n = currentIndex
            while (n == currentIndex) n = (Math.random() * tracks.size).toInt()
            return playIndex(n)
        }
        val n = currentIndex + 1
        return playIndex(if (n >= tracks.size) 0 else n)
    }

    fun prev(): Boolean {
        if (tracks.isEmpty()) return false
        val n = currentIndex - 1
        return playIndex(if (n < 0) tracks.size - 1 else n)
    }

    /** 当前状态快照，EventChannel 与 MethodChannel 共用。 */
    fun status(): Map<String, Any> {
        val mp = player
        return mapOf(
            "index" to currentIndex,
            "playing" to isPlaying,
            "position" to (mp?.currentPosition?.toLong() ?: 0L),
            "duration" to (mp?.duration?.toLong() ?: 0L),
            "loopMode" to loopMode,
            "title" to (playbackTrack?.title ?: tracks.getOrNull(currentIndex)?.title ?: ""),
        )
    }

    private fun onTrackFinished() {
        when (loopMode) {
            LOOP_SINGLE -> {
                val mp = player ?: return
                runCatching {
                    mp.seekTo(0)
                    mp.start()
                }
                updateSessionState(force = true)
                emitStatus()
            }
            else -> next()
        }
    }

    private fun emitStatus() {
        mainHandler.post {
            onStatus?.invoke(status())
            updateSessionState()
        }
    }

    private fun startTicker() {
        if (ticking) return
        ticking = true
        mainHandler.post(ticker)
    }

    private fun stopTicker() {
        ticking = false
        mainHandler.removeCallbacks(ticker)
    }

    private fun releasePlayer() {
        player?.let { mp ->
            try {
                if (mp.isPlaying) mp.stop()
            } catch (_: Exception) {
            }
            try {
                mp.reset()
            } catch (_: Exception) {
            }
            try {
                mp.release()
            } catch (_: Exception) {
            }
        }
        player = null
    }

    // -------------------- 系统媒体通道（MediaSession / 通知） --------------------

    private fun requestAudioFocus(): Boolean {
        if (hasAudioFocus) return true
        val granted = if (Build.VERSION.SDK_INT >= 26) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(audioAttributes)
                .setAcceptsDelayedFocusGain(false)
                .setWillPauseWhenDucked(false)
                .setOnAudioFocusChangeListener(focusListener, mainHandler)
                .build()
            audioFocusRequest = req
            audioManager.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                focusListener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN,
            ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
        hasAudioFocus = granted
        return granted
    }

    private fun abandonAudioFocus() {
        if (Build.VERSION.SDK_INT >= 26) {
            audioFocusRequest?.let { req ->
                runCatching { audioManager.abandonAudioFocusRequest(req) }
            }
            audioFocusRequest = null
        } else {
            @Suppress("DEPRECATION")
            runCatching { audioManager.abandonAudioFocus(focusListener) }
        }
        hasAudioFocus = false
    }

    private fun updateMetadata(track: Track, art: Bitmap?) {
        val title = track.title.ifBlank { File(track.path).nameWithoutExtension }
        val duration = if (player != null && !preparing) {
            runCatching { player!!.duration.toLong() }.getOrDefault(track.durationMs)
        } else {
            track.durationMs
        }
        val builder = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, title)
            .putString(
                MediaMetadata.METADATA_KEY_ARTIST,
                track.artist.ifBlank { "未知艺术家" },
            )
            .putString(MediaMetadata.METADATA_KEY_ALBUM, track.album)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, duration.coerceAtLeast(0L))
        if (art != null) {
            builder.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, art)
            builder.putBitmap(MediaMetadata.METADATA_KEY_ART, art)
        }
        mediaSession.setMetadata(builder.build())
    }

    /** 读取音频文件内嵌封面（若有），异步解码后更新到媒体卡片。 */
    private fun loadArtwork(track: Track) {
        if (track.path.isBlank()) return
        Thread {
            var art: Bitmap? = null
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(track.path)
                val bytes = retriever.embeddedPicture
                if (bytes != null && bytes.isNotEmpty()) {
                    art = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                }
            } catch (_: Exception) {
            } finally {
                runCatching { retriever.release() }
            }
            val decoded = art ?: return@Thread
            mainHandler.post {
                if (playbackTrack?.path == track.path) {
                    artwork = decoded
                    updateMetadata(track, decoded)
                    publishNotification()
                }
            }
        }.start()
    }

    private fun updateSessionState(force: Boolean = false) {
        val mp = player
        val state = when {
            !sessionActive -> PlaybackState.STATE_NONE
            mp == null -> PlaybackState.STATE_BUFFERING
            preparing -> PlaybackState.STATE_BUFFERING
            isPlaying -> PlaybackState.STATE_PLAYING
            else -> PlaybackState.STATE_PAUSED
        }
        val now = SystemClock.elapsedRealtime()
        if (!force && state == lastSessionState &&
            now - lastSessionUpdateAt < SESSION_POSITION_INTERVAL_MS
        ) {
            return
        }
        val position = if (mp != null && !preparing) {
            runCatching { mp.currentPosition.toLong() }.getOrDefault(0L)
        } else {
            0L
        }
        val speed = if (state == PlaybackState.STATE_PLAYING) 1f else 0f
        val actions = PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SKIP_TO_NEXT or
            PlaybackState.ACTION_SKIP_TO_PREVIOUS or
            PlaybackState.ACTION_SEEK_TO or
            PlaybackState.ACTION_STOP
        mediaSession.setPlaybackState(
            PlaybackState.Builder()
                .setActions(actions)
                .setState(state, position, speed)
                .build()
        )
        lastSessionState = state
        lastSessionUpdateAt = now
    }

    private fun publishNotification() {
        if (!sessionActive) return
        runCatching {
            notificationManager.notify(
                MusicPlaybackService.NOTIFICATION_ID,
                buildNotification(),
            )
        }
    }

    /** 供播放服务在 startForeground 时构建常驻媒体通知。 */
    fun buildNotification(): Notification {
        val track = playbackTrack
        val playing = isPlaying
        val title = track?.title?.takeIf { it.isNotBlank() } ?: "正在播放"
        val subtitle = track?.let { t ->
            listOf(t.artist, t.album).filter { it.isNotBlank() }.joinToString(" · ")
        }?.takeIf { it.isNotBlank() } ?: "本地音乐"

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_music)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setContentIntent(contentPendingIntent())
            .setDeleteIntent(actionPendingIntent(MusicPlaybackService.ACTION_STOP, 9))
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            .setOngoing(playing)
            .setCategory(Notification.CATEGORY_TRANSPORT)
            .setColor(Color.rgb(76, 175, 80))
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(context, android.R.drawable.ic_media_previous),
                    "上一首",
                    actionPendingIntent(MusicPlaybackService.ACTION_PREV, 1),
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(
                        context,
                        if (playing) android.R.drawable.ic_media_pause
                        else android.R.drawable.ic_media_play,
                    ),
                    if (playing) "暂停" else "播放",
                    actionPendingIntent(MusicPlaybackService.ACTION_TOGGLE, 2),
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(context, android.R.drawable.ic_media_next),
                    "下一首",
                    actionPendingIntent(MusicPlaybackService.ACTION_NEXT, 3),
                ).build()
            )
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(mediaSession.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        // Android 16+ 实时活动：播放时请求提升为状态栏胶囊（控制中心媒体卡片
        // 本身由 MediaSession 驱动，不依赖这项）。
        if (Build.VERSION.SDK_INT >= 36) {
            builder.setRequestPromotedOngoing(playing)
            if (playing) builder.setShortCriticalText("播放中")
        }
        return builder.build()
    }

    private fun contentPendingIntent(): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun actionPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, MusicPlaybackService::class.java).apply {
            this.action = action
        }
        return PendingIntent.getService(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun ensurePlaybackService() {
        if (serviceRunning) return
        serviceRunning = true
        try {
            MusicPlaybackService.start(context)
        } catch (_: Exception) {
            serviceRunning = false
        }
    }

    fun onServiceCreated() {
        serviceRunning = true
    }

    fun onServiceDestroyed() {
        serviceRunning = false
        if (sessionActive) stop()
    }

    fun release() {
        stop()
    }

    private fun Track.toMap(): Map<String, Any> = mapOf(
        "id" to id,
        "title" to title,
        "artist" to artist,
        "album" to album,
        "duration" to durationMs,
        "path" to path,
    )
}
