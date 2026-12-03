package com.driftinblock.zvmanager

import android.content.ContentResolver
import android.content.Context
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import java.io.File

/**
 * 本地音乐播放引擎（零第三方依赖，基于系统 MediaPlayer）。
 *
 * 职责：扫描本机音频、播放控制、循环模式、播放状态推送。
 * 用 applicationContext，避免持有 Activity 造成泄漏；切页面/旋转不影响播放。
 */
class MusicEngine(private val context: Context) {

    /** 循环模式：0=顺序列表，1=单曲循环，2=随机。 */
    var loopMode: Int = LOOP_SEQUENCE

    private var player: MediaPlayer? = null
    private var tracks: MutableList<Track> = mutableListOf()
    private var currentIndex: Int = -1
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ticker = object : Runnable {
        override fun run() {
            emitStatus()
            mainHandler.postDelayed(this, STATUS_INTERVAL_MS)
        }
    }
    private var ticking = false
    private var onStatus: ((Map<String, Any>) -> Unit)? = null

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
        private const val STATUS_INTERVAL_MS = 300L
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
        val path = tracks[index].path
        return playPath(path)
    }

    /** 按文件路径播放（用于外部传入）。 */
    fun playPath(path: String): Boolean {
        if (path.isBlank() || !File(path).exists()) return false
        releasePlayer()
        val mp = MediaPlayer()
        player = mp
        try {
            mp.setDataSource(path)
            mp.setOnPreparedListener {
                it.start()
                startTicker()
                emitStatus()
            }
            mp.setOnCompletionListener { onTrackFinished() }
            mp.setOnErrorListener { _, _, _ ->
                emitStatus()
                true
            }
            mp.prepareAsync()
            return true
        } catch (e: Exception) {
            releasePlayer()
            return false
        }
    }

    fun pause() {
        player?.takeIf { it.isPlaying }?.pause()
        emitStatus()
    }

    fun resume() {
        player?.takeIf { !it.isPlaying }?.start()
        startTicker()
        emitStatus()
    }

    fun toggle(): Boolean {
        val mp = player
        if (mp == null) {
            if (currentIndex in tracks.indices) playIndex(currentIndex)
            return true
        }
        if (mp.isPlaying) pause() else resume()
        return mp.isPlaying
    }

    val isPlaying: Boolean
        get() = player?.isPlaying == true

    fun seek(ms: Int) {
        val mp = player ?: return
        val target = ms.coerceIn(0, mp.duration)
        try {
            mp.seekTo(target)
        } catch (e: Exception) {
        }
        emitStatus()
    }

    fun stop() {
        releasePlayer()
        stopTicker()
        emitStatus()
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
            "title" to (tracks.getOrNull(currentIndex)?.title ?: ""),
        )
    }

    private fun onTrackFinished() {
        when (loopMode) {
            LOOP_SINGLE -> playIndex(currentIndex)
            else -> next()
        }
    }

    private fun emitStatus() {
        mainHandler.post { onStatus?.invoke(status()) }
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
                mp.reset()
                mp.release()
            } catch (e: Exception) {
            }
        }
        player = null
    }

    fun release() {
        stopTicker()
        releasePlayer()
        onStatus = null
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
