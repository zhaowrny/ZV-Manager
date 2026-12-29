import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// 系统通知服务：把服务器状态事件推送到 Android 通知栏。
///
/// 设计要点：
/// - **绝不阻断主流程**：所有插件调用都包了 try/catch。Web 端、用户拒绝权限、
///   厂商 ROM 屏蔽通知时静默降级，只记一条 debugPrint，不让监控逻辑崩掉；
/// - **单例**：监控服务与设置页共用同一个实例，避免重复注册通知通道；
/// - **懒初始化**：只有真正要用时才初始化，不给冷启动增加负担
///   （App 启动已经有一段 6 秒的加载兜底，不该再塞一个插件初始化进去）。
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// 通知通道 id：Android 8+ 的通道一旦创建，重要性就只能由用户改，
  /// 所以这里的 id 要保持永久稳定，换名字会让旧通道失效。
  static const String _channelId = 'zv_server_monitor';
  static const String _channelName = '服务器状态监控';
  static const String _channelDesc = '服务器离线、恢复与玩家上线提醒';

  /// 实时活动（Android 16+ Live Updates）通知 id 与通道。
  /// 通道 importance 不能是 min，否则系统不会提升为实时活动。
  static const int liveDownloadsNotificationId = 42002;
  static const String _downloadsChannelId = 'zv_live_downloads';
  static const String _downloadsChannelName = '下载任务';
  static const String _downloadsChannelDesc = '后台下载与更新进度实时活动';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _permission = false;

  /// 初始化成功且拿到通知权限，才认为可以真正弹通知。
  bool get isReady => _initialized && _permission;

  /// 初始化插件与通知通道。重复调用安全。
  Future<void> init() async {
    if (kIsWeb || _initialized) return;
    try {
      // 图标必须指向 res/drawable 下的纯白剪影，见 ic_stat_monitor.xml
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_monitor'),
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
      await _createLiveChannels();
    } catch (e) {
      debugPrint('通知服务初始化失败: $e');
    }
  }

  /// 请求通知权限（Android 13+ 必须运行时授权；更低版本直接视为已授权）。
  ///
  /// 返回最终是否可用。授权被拒时不影响监控继续跑，只是不弹通知。
  Future<bool> ensurePermission({bool request = true}) async {
    if (kIsWeb) return false;
    await init();
    if (!_initialized) return false;
    if (_permission) return true;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final bool? result;
      if (request) {
        result = await android?.requestNotificationsPermission();
      } else {
        result = await android?.areNotificationsEnabled();
      }
      // 低版本系统该方法可能返回 null，此时按「已授权」处理
      _permission = result ?? true;
    } catch (e) {
      debugPrint('请求通知权限失败: $e');
      _permission = false;
    }
    return _permission;
  }

  /// 静默检查「现在能不能发通知」：初始化插件 + 查询系统是否已允许，
  /// **不会弹授权框**。用于 App 重启后恢复监控时判断，避免每次冷启动
  /// 都拿系统权限弹窗打扰用户。
  Future<bool> _ensureReady() async {
    if (kIsWeb) return false;
    await init();
    if (!_initialized) return false;
    if (_permission) return true;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await android?.areNotificationsEnabled();
      _permission = enabled ?? true;
    } catch (e) {
      debugPrint('查询通知开关失败: $e');
      _permission = false;
    }
    return _permission;
  }

  /// 弹一条通知。[id] 相同会覆盖上一条，调用方应使用递增 id。
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!await _ensureReady()) return;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        // 长文本（多个玩家同时上线）展开后能看全，而不是被截断
        styleInformation: BigTextStyleInformation(body),
      ),
    );
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (e) {
      debugPrint('发送通知失败: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> _createLiveChannels() async {
    try {
      final android = _android;
      if (android == null) return;
      await android.createNotificationChannel(const AndroidNotificationChannel(
        _downloadsChannelId,
        _downloadsChannelName,
        description: _downloadsChannelDesc,
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      ));
    } catch (e) {
      debugPrint('创建实时活动通知通道失败: $e');
    }
  }

  AndroidNotificationDetails _liveDetails({
    required String channelId,
    required String channelName,
    required String channelDesc,
    required String icon,
    required AndroidNotificationCategory category,
    required int progress,
    required bool indeterminate,
    required String shortCriticalText,
  }) {
    return AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      icon: icon,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      playSound: false,
      enableVibration: false,
      channelShowBadge: false,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
      requestPromotedOngoing: true,
      shortCriticalText: shortCriticalText,
      category: category,
      styleInformation: ProgressStyleInformation(
        const [ProgressStyleSegment(1000)],
        progress: progress.clamp(0, 1000),
        progressIndeterminate: indeterminate,
        styledByProgress: true,
      ),
    );
  }

  AndroidNotificationDetails _downloadsDetails({
    required int progress,
    required bool indeterminate,
    required String shortCriticalText,
  }) =>
      _liveDetails(
        channelId: _downloadsChannelId,
        channelName: _downloadsChannelName,
        channelDesc: _downloadsChannelDesc,
        icon: 'ic_stat_download',
        category: AndroidNotificationCategory.progress,
        progress: progress,
        indeterminate: indeterminate,
        shortCriticalText: shortCriticalText,
      );

  /// 更新下载实时活动通知（不启动前台服务）。
  Future<bool> showLiveDownloads({
    required String title,
    required String body,
    required int progress,
    required bool indeterminate,
    required String shortCriticalText,
  }) async {
    if (!await _ensureReady()) return false;
    try {
      await _plugin.show(
        id: liveDownloadsNotificationId,
        title: title,
        body: body,
        payload: 'live_downloads',
        notificationDetails: NotificationDetails(
          android: _downloadsDetails(
            progress: progress,
            indeterminate: indeterminate,
            shortCriticalText: shortCriticalText,
          ),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('更新下载实时活动失败: $e');
      return false;
    }
  }

  /// 以数据同步前台服务形式启动 / 更新下载实时活动。
  Future<bool> startLiveDownloadsForeground({
    required String title,
    required String body,
    required int progress,
    required bool indeterminate,
    required String shortCriticalText,
  }) async {
    if (!await _ensureReady()) return false;
    final android = _android;
    if (android == null) return false;
    try {
      await android.startForegroundService(
        id: liveDownloadsNotificationId,
        title: title,
        body: body,
        payload: 'live_downloads',
        notificationDetails: _downloadsDetails(
          progress: progress,
          indeterminate: indeterminate,
          shortCriticalText: shortCriticalText,
        ),
        startType: AndroidServiceStartType.startSticky,
        foregroundServiceTypes: const {
          AndroidServiceForegroundType.foregroundServiceTypeDataSync,
        },
      );
      return true;
    } catch (e) {
      debugPrint('启动下载前台服务失败: $e');
      return false;
    }
  }

  Future<void> cancelLive(int id) async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('取消实时活动通知失败: $e');
    }
  }

  Future<void> stopForegroundService() async {
    if (!_initialized) return;
    try {
      await _android?.stopForegroundService();
    } catch (e) {
      debugPrint('停止前台服务失败: $e');
    }
  }

  Future<bool> canPostPromotedNotifications() async {
    await init();
    if (!_initialized) return false;
    try {
      return await _android?.canPostPromotedNotifications() ?? false;
    } catch (e) {
      debugPrint('查询实时活动能力失败: $e');
      return false;
    }
  }
}
