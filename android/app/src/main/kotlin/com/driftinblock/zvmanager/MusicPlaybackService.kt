package com.driftinblock.zvmanager

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.content.ContextCompat

/**
 * 音乐播放前台服务：承载 MediaSession + MediaStyle 通知。
 *
 * 系统控制中心/锁屏的媒体卡片由 MediaSession 驱动，通知由本服务以
 * foregroundServiceType=mediaPlayback 保持前台，保证退到后台后仍可切歌。
 * 服务本身不持有播放器，播放状态全部在 [MusicEngine] 单例中。
 */
class MusicPlaybackService : Service() {

    companion object {
        const val NOTIFICATION_ID = 42001
        const val ACTION_PLAY_INDEX = "com.driftinblock.zvmanager.music.action.PLAY_INDEX"
        const val ACTION_PLAY_PATH = "com.driftinblock.zvmanager.music.action.PLAY_PATH"
        const val ACTION_TOGGLE = "com.driftinblock.zvmanager.music.action.TOGGLE"
        const val ACTION_PAUSE = "com.driftinblock.zvmanager.music.action.PAUSE"
        const val ACTION_RESUME = "com.driftinblock.zvmanager.music.action.RESUME"
        const val ACTION_NEXT = "com.driftinblock.zvmanager.music.action.NEXT"
        const val ACTION_PREV = "com.driftinblock.zvmanager.music.action.PREV"
        const val ACTION_STOP = "com.driftinblock.zvmanager.music.action.STOP"
        const val EXTRA_INDEX = "index"
        const val EXTRA_PATH = "path"

        fun start(context: Context) {
            ContextCompat.startForegroundService(
                context,
                Intent(context, MusicPlaybackService::class.java),
            )
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, MusicPlaybackService::class.java))
        }
    }

    private var engine: MusicEngine? = null

    override fun onCreate() {
        super.onCreate()
        engine = MusicEngine.get(applicationContext).also { it.onServiceCreated() }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val engine = engine ?: MusicEngine.get(applicationContext).also {
            this.engine = it
            it.onServiceCreated()
        }
        when (intent?.action) {
            ACTION_PLAY_INDEX -> engine.playIndex(intent.getIntExtra(EXTRA_INDEX, -1))
            ACTION_PLAY_PATH -> engine.playPath(intent.getStringExtra(EXTRA_PATH) ?: "")
            ACTION_TOGGLE -> engine.toggle()
            ACTION_PAUSE -> engine.pause()
            ACTION_RESUME -> engine.resume()
            ACTION_NEXT -> engine.next()
            ACTION_PREV -> engine.prev()
            ACTION_STOP -> engine.stop()
        }

        if (engine.isSessionActive) {
            val notification = engine.buildNotification()
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            return START_NOT_STICKY
        }

        stopForegroundCompat()
        stopSelf()
        return START_NOT_STICKY
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    override fun onDestroy() {
        engine?.onServiceDestroyed()
        engine = null
        super.onDestroy()
    }
}
