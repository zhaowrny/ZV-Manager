package com.driftinblock.zvmanager

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "mc_server_manager/update"
        const val PROGRESS_CHANNEL = "mc_server_manager/down_progress"
        const val MUSIC_CHANNEL = "mc_server_manager/music"
        const val MUSIC_STATUS_CHANNEL = "mc_server_manager/music_status"
        const val NETWORK_CHANNEL = "mc_server_manager/network"
        const val ARG_URL = "url"
        const val ARG_FILENAME = "filename"
        const val REQ_AUDIO_PERMISSION = 3001
        const val REQ_LOCAL_NETWORK_PERMISSION = 3002
        const val ANDROID_16_SDK = 36

        /** Android 13+ 读音频用 READ_MEDIA_AUDIO，低版本用 READ_EXTERNAL_STORAGE。 */
        val AUDIO_PERMISSION: String
            get() = if (android.os.Build.VERSION.SDK_INT >= 33) {
                Manifest.permission.READ_MEDIA_AUDIO
            } else {
                Manifest.permission.READ_EXTERNAL_STORAGE
            }

        /** 是否正在下载，防止并发下载到同一文件 */
        val downloading = AtomicBoolean(false)

        /** 下载进度推送事件流（由 Flutter 订阅） */
        val progressSink = AtomicReference<EventChannel.EventSink?>(null)
    }

    /** 本地音乐播放引擎（延迟初始化，首次用到时才创建）。 */
    private var musicEngine: MusicEngine? = null

    /** 权限请求回调（挂起，等用户授权后回传结果）。 */
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingNetworkPermissionResult: MethodChannel.Result? = null

    private fun hasAudioPermission(): Boolean =
        ContextCompat.checkSelfPermission(this, AUDIO_PERMISSION) ==
            PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_AUDIO_PERMISSION) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
        if (requestCode == REQ_LOCAL_NETWORK_PERMISSION) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNetworkPermissionResult?.success(granted)
            pendingNetworkPermissionResult = null
        }
    }

    private fun getMusicEngine(): MusicEngine =
        MusicEngine.get(applicationContext).also { musicEngine = it }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setupMusicChannels(flutterEngine)
        setupNetworkChannel(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "downloadAndInstall" -> {
                    val url = call.argument<String>(ARG_URL)
                    val filename = call.argument<String>(ARG_FILENAME)
                    if (url.isNullOrBlank()) {
                        result.error("BAD_ARGS", "下载地址为空", null)
                    } else if (!downloading.compareAndSet(false, true)) {
                        // 已有下载正在进行，拒绝并发，避免文件写坏
                        result.error("BUSY", "正在下载，请稍候", null)
                    } else {
                        downloadAndInstall(url, filename ?: "latest.apk", result)
                    }
                }
                "openUrl" -> {
                    val url = call.argument<String>(ARG_URL)
                    if (url.isNullOrBlank()) {
                        result.error("BAD_ARGS", "链接为空", null)
                    } else {
                        try {
                            startActivity(
                                Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                            )
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.error("NO_BROWSER", "无法打开链接", null)
                        }
                    }
                }
                // 拉起系统桌面（启动器）：市面大众安卓手机都注册了 HOME category。
                // 用 ACTION_MAIN + CATEGORY_HOME 回桌面，不依赖具体厂商启动器包名。
                // 把已下载的文件通过系统分享面板导出（用户可选保存到「文件」/网盘等）
                "shareFile" -> {
                    val path = call.argument<String>("path")
                    val file = if (path.isNullOrBlank()) null else File(path)
                    if (file == null || !file.exists()) {
                        result.error("FILE_NOT_FOUND", "文件不存在", null)
                    } else {
                        try {
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file,
                            )
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = "*/*"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(intent, "分享文件"))
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.error("NO_SHARE_TARGET", "未找到可用的分享应用", e.message)
                        }
                    }
                }
                "launchHome" -> {
                    try {
                        val intent = Intent(Intent.ACTION_MAIN).apply {
                            addCategory(Intent.CATEGORY_HOME)
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.error("NO_LAUNCHER", "未找到系统桌面", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PROGRESS_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                progressSink.set(events)
            }

            override fun onCancel(arguments: Any?) {
                progressSink.set(null)
            }
        })
    }

    /**
     * Android 16+ 本地网络保护（Local Network Protection）：
     * 访问局域网地址前必须拿到 ACCESS_LOCAL_NETWORK 运行时权限。
     * 旧系统直接返回 true，不打扰用户。
     */
    private fun setupNetworkChannel(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NETWORK_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "ensureLocalNetworkPermission" -> {
                    if (android.os.Build.VERSION.SDK_INT < ANDROID_16_SDK) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    if (ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.ACCESS_LOCAL_NETWORK,
                        ) == PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    if (pendingNetworkPermissionResult != null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    pendingNetworkPermissionResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.ACCESS_LOCAL_NETWORK),
                        REQ_LOCAL_NETWORK_PERMISSION,
                    )
                }
                else -> result.notImplemented()
            }
        }
    }

    /** 本地音乐：指令通道 + 状态推送通道。 */
    private fun setupMusicChannels(flutterEngine: FlutterEngine) {
        val engine = getMusicEngine()
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, MUSIC_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "scan" -> {
                    // 扫描可能耗时，放到后台线程，结果回主线程
                    Thread {
                        val list = engine.scan()
                        runOnUiThread { result.success(list) }
                    }.start()
                }
                "playIndex" -> result.success(engine.playIndex(call.argument<Int>("index") ?: -1))
                "playPath" -> result.success(engine.playPath(call.argument<String>("path") ?: ""))
                "pause" -> { engine.pause(); result.success(null) }
                "resume" -> { engine.resume(); result.success(null) }
                "toggle" -> result.success(engine.toggle())
                "seek" -> { engine.seek(call.argument<Int>("ms") ?: 0); result.success(null) }
                "stop" -> { engine.stop(); result.success(null) }
                "next" -> result.success(engine.next())
                "prev" -> result.success(engine.prev())
                "setLoopMode" -> {
                    engine.loopMode = (call.argument<Int>("mode") ?: 0).coerceIn(0, 2)
                    result.success(engine.loopMode)
                }
                "status" -> result.success(engine.status())
                "hasPermission" -> result.success(hasAudioPermission())
                "requestPermission" -> {
                    if (hasAudioPermission()) {
                        result.success(true)
                    } else {
                        pendingPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(AUDIO_PERMISSION),
                            REQ_AUDIO_PERMISSION,
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, MUSIC_STATUS_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    engine.setStatusListener { status ->
                        runOnUiThread { events?.success(status) }
                    }
                    // 订阅后立即推一次当前状态
                    runOnUiThread { events?.success(engine.status()) }
                }

                override fun onCancel(arguments: Any?) {
                    engine.setStatusListener { }
                }
            }
        )
    }

    override fun onDestroy() {
        // 播放由 MusicPlaybackService 前台服务保活，Activity 销毁（退后台、配置变化）
        // 不能释放引擎；这里只清掉指向本 Activity 的状态监听，避免泄漏。
        musicEngine?.setStatusListener { }
        musicEngine = null
        super.onDestroy()
    }

    private fun sendProgress(downloaded: Long, total: Long) {
        val sink = progressSink.get() ?: return
        val percent = if (total > 0) downloaded.toDouble() / total else 0.0
        val payload = HashMap<String, Any>()
        payload["downloaded"] = downloaded
        payload["total"] = total
        payload["percent"] = percent
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            runCatching { sink.success(payload) }
        }
    }

    private fun downloadAndInstall(
        url: String,
        filename: String,
        result: MethodChannel.Result,
    ) {
        Thread {
            try {
                val dir = File(cacheDir, "apk").apply { mkdirs() }
                val file = File(dir, filename)
                // 删除旧的半成品/残留文件，保证安装的是最新完整文件
                file.delete()

                val connection = java.net.URL(url).openConnection()
                connection.setRequestProperty("User-Agent", "ZVManager")
                connection.connectTimeout = 15_000
                connection.readTimeout = 30_000
                val total = connection.contentLengthLong

                val buffer = ByteArray(8 * 1024)
                var downloaded = 0L
                var lastSent = 0L
                connection.inputStream.use { input ->
                    file.outputStream().use { output ->
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            downloaded += read
                            // 每约 256KB 推送一次进度，避免高频回调卡顿
                            if (downloaded - lastSent >= 256 * 1024 || downloaded >= total) {
                                sendProgress(downloaded, total)
                                lastSent = downloaded
                            }
                        }
                    }
                }
                // 确保最终 100% 进度已推送
                if (lastSent < downloaded) {
                    sendProgress(downloaded, total)
                }

                if (file.length() == 0L) {
                    file.delete()
                    runOnUiThread { result.error("DOWNLOAD_FAILED", "下载文件为空", null) }
                    return@Thread
                }

                val uri = FileProvider.getUriForFile(
                    this,
                    "$packageName.fileprovider",
                    file,
                )
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivity(intent)
                runOnUiThread { result.success(null) }
            } catch (e: ActivityNotFoundException) {
                runOnUiThread { result.error("INSTALL_NOT_FOUND", "未找到可用的安装器", e.message) }
            } catch (e: Exception) {
                runOnUiThread { result.error("DOWNLOAD_FAILED", "下载失败：${e.message}", null) }
            } finally {
                downloading.set(false)
            }
        }.start()
    }
}