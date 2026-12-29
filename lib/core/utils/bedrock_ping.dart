import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'local_network_permission.dart';

/// 基岩版 UDP 状态探测结果（RakNet Unconnected Ping / Pong）。
class BedrockPingResult {
  final bool online;
  final String serverName;
  final String version;
  final int playerCount;
  final int maxPlayers;
  final String gameMode;
  final int latencyMs;

  const BedrockPingResult({
    required this.online,
    this.serverName = '',
    this.version = '',
    this.playerCount = 0,
    this.maxPlayers = 0,
    this.gameMode = '',
    this.latencyMs = 0,
  });

  factory BedrockPingResult.offline({int latencyMs = 0}) =>
      BedrockPingResult(online: false, latencyMs: latencyMs);
}

/// 解析 Unconnected Pong 的 MCPE 字符串，格式不合法返回 null。
///
/// 典型 payload：
/// `MCPE|My World|685|1.21.60|3|20|12345|My World|Survival|0|19132|19132`
/// 也可能是带额外字段的 `MCPEDL|...`，前 6 段布局一致。
BedrockPingResult? parseBedrockPong(String payload, {int latencyMs = 0}) {
  final parts = payload.split('|');
  if (parts.length < 6) return null;
  if (parts[0] != 'MCPE' && parts[0] != 'MCPEDL') return null;
  return BedrockPingResult(
    online: true,
    serverName: parts[1],
    version: parts[3],
    playerCount: int.tryParse(parts[4]) ?? 0,
    maxPlayers: int.tryParse(parts[5]) ?? 0,
    gameMode: parts.length > 8 ? parts[8] : '',
    latencyMs: latencyMs,
  );
}

/// 基岩版服务器状态探测。
///
/// 官方 Bedrock Dedicated Server 不内置 RCON，因此在线状态通过 UDP 19132
/// 的 RakNet Unconnected Ping 获取；命令执行仍需服务端开启 RCON 桥。
class BedrockPing {
  static const int defaultPort = 19132;
  static const Duration timeout = Duration(seconds: 3);

  /// RakNet 协议固定的 16 字节 Magic 值。
  static const List<int> magic = <int>[
    0x00,
    0xFF,
    0xFF,
    0x00,
    0xFE,
    0xFE,
    0xFE,
    0xFE,
    0xFD,
    0xFD,
    0xFD,
    0xFD,
    0x12,
    0x34,
    0x56,
    0x78,
  ];

  /// 构造 Unconnected Ping 包（0x01 + 时间戳 + Magic + 客户端 GUID）。
  static Uint8List buildPingPacket({int timeMs = 0}) {
    final builder = BytesBuilder(copy: false);
    final header = ByteData(9)
      ..setUint8(0, 0x01)
      ..setInt64(1, timeMs);
    builder.add(header.buffer.asUint8List());
    builder.add(Uint8List.fromList(magic));
    builder.add(Uint8List(8));
    return builder.toBytes();
  }

  /// 从 UDP 数据报中提取 MCPE 字符串；非 0x1C 包或 Magic 不匹配返回 null。
  static String? parsePongPayload(Uint8List data) {
    if (data.length < 35 || data[0] != 0x1C) return null;
    for (var i = 0; i < magic.length; i++) {
      if (data[17 + i] != magic[i]) return null;
    }
    final length = ByteData.sublistView(data, 33, 35).getUint16(0);
    if (data.length < 35 + length) return null;
    return utf8.decode(data.sublist(35, 35 + length), allowMalformed: true);
  }

  /// 向 [host]:[port] 发送一次 Unconnected Ping 并等待响应。
  /// 超时 / 网络异常一律返回 offline，不抛异常，避免影响状态轮询。
  static Future<BedrockPingResult> ping(String host,
      {int port = defaultPort}) async {
    final stopwatch = Stopwatch()..start();
    RawDatagramSocket? socket;
    try {
      await LocalNetworkPermission.ensureForHost(host);
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final s = socket;
      final result = await _waitForPong(
        s,
        host: host,
        port: port,
        stopwatch: stopwatch,
      );
      return result;
    } catch (e) {
      return BedrockPingResult.offline(
          latencyMs: stopwatch.elapsedMilliseconds);
    } finally {
      socket?.close();
    }
  }

  static Future<BedrockPingResult> _waitForPong(
    RawDatagramSocket socket, {
    required String host,
    required int port,
    required Stopwatch stopwatch,
  }) async {
    final completer = Completer<BedrockPingResult?>();
    socket.listen((event) {
      if (event != RawSocketEvent.read || completer.isCompleted) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final payload = parsePongPayload(datagram.data);
      if (payload == null) return;
      final parsed = parseBedrockPong(
        payload,
        latencyMs: stopwatch.elapsedMilliseconds,
      );
      if (parsed != null) completer.complete(parsed);
    });

    final addresses =
        await InternetAddress.lookup(host, type: InternetAddressType.IPv4);
    if (addresses.isEmpty) return BedrockPingResult.offline();
    socket.send(
      buildPingPacket(timeMs: DateTime.now().millisecondsSinceEpoch),
      addresses.first,
      port,
    );

    final result = await completer.future.timeout(
      timeout,
      onTimeout: () => null,
    );
    return result ??
        BedrockPingResult.offline(latencyMs: stopwatch.elapsedMilliseconds);
  }
}
