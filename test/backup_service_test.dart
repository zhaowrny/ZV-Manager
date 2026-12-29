import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zv_manager/core/services/backup_service.dart';
import 'package:zv_manager/providers/server_provider.dart';

/// 备份数据格式的纯逻辑验证。
/// 不依赖平台通道（SharedPreferences/文件系统），只验证序列化契约。
void main() {
  group('备份数据格式', () {
    test('服务器配置 toJson/fromJson 往返一致', () {
      final original = ServerConfig(
        id: 'srv-1',
        name: '测试服务器',
        host: 'mc.example.com',
        port: 25575,
        password: 'rcon-secret',
        sshEnabled: true,
        sshPort: 2222,
        sshUser: 'admin',
        sshPassword: 'ssh-secret',
        isDemo: false,
      );

      final json = original.toJson();
      final restored = ServerConfig.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.name, original.name);
      expect(restored.host, original.host);
      expect(restored.port, original.port);
      expect(restored.password, original.password);
      expect(restored.sshEnabled, isTrue);
      expect(restored.sshPort, 2222);
      expect(restored.sshUser, 'admin');
      expect(restored.sshPassword, 'ssh-secret');
      expect(restored.isDemo, isFalse);
    });

    test('备份 payload 序列化后包含完整字段', () {
      final servers = [
        ServerConfig(
          id: 'srv-1',
          name: '主服务器',
          host: 'main.example.com',
          port: 25575,
          password: 'pass1',
        ).toJson(),
      ];
      final payload = <String, dynamic>{
        'format': 'zvmanager-backup',
        'version': 1,
        'createdAt': DateTime(2026, 12, 11, 12, 0).toIso8601String(),
        'appVersion': '2.7.0',
        'servers': servers,
        'prefs': {'app_language': 'zh', 'glass_enabled': true},
        'secure': {'aiModel': 'deepseek-chat'},
      };

      final encoded = jsonEncode(payload);
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;

      expect(decoded['format'], 'zvmanager-backup');
      expect(decoded['version'], 1);
      expect(decoded['appVersion'], '2.7.0');
      final decodedServers = decoded['servers'] as List;
      expect(decodedServers.length, 1);
      final srv = ServerConfig.fromJson(
          Map<String, dynamic>.from(decodedServers.first as Map));
      expect(srv.name, '主服务器');
      expect(srv.password, 'pass1');
      // API Key 不应出现在备份中
      expect(encoded.contains('api_key'), isFalse);
      expect(encoded.contains('apiKey'), isFalse);
    });

    test('备份前脱敏：SSH 私钥与口令被移除，认证方式保留', () {
      final servers = [
        ServerConfig(
          id: 'srv-key',
          name: '私钥服务器',
          host: 'key.example.com',
          port: 25575,
          password: 'rcon-pass',
          sshEnabled: true,
          sshUser: 'root',
          sshAuthMethod: SshAuthMethod.privateKey,
          sshPrivateKey:
              '-----BEGIN OPENSSH PRIVATE KEY-----\nsecret\n-----END OPENSSH PRIVATE KEY-----',
          sshPassphrase: 'key-passphrase',
        ).toJson(),
        ServerConfig(
          id: 'srv-pw',
          name: '密码服务器',
          host: 'pw.example.com',
          port: 25575,
          password: 'rcon-pass',
          sshEnabled: true,
          sshUser: 'root',
          sshPassword: 'ssh-pass',
        ).toJson(),
      ];

      final sanitized = BackupService.sanitizeServersForBackup(servers);
      final encoded = jsonEncode(sanitized);

      // 私钥与口令绝不进入备份
      expect(encoded.contains('OPENSSH PRIVATE KEY'), isFalse);
      expect(encoded.contains('key-passphrase'), isFalse);
      for (final raw in sanitized) {
        expect(raw.containsKey('sshPrivateKey'), isFalse);
        expect(raw.containsKey('sshPassphrase'), isFalse);
      }

      // 认证方式保留：恢复后仍显示为私钥登录（key 为空需重新填写）
      final restored = ServerConfig.fromJson(
        Map<String, dynamic>.from(sanitized.first),
      );
      expect(restored.sshAuthMethod, SshAuthMethod.privateKey);
      expect(restored.sshPrivateKey, '');
      expect(restored.sshPassphrase, '');
      // 密码服务器不受影响
      final pw = ServerConfig.fromJson(
        Map<String, dynamic>.from(sanitized.last),
      );
      expect(pw.sshPassword, 'ssh-pass');
    });

    test('旧版服务器配置缺 SSH 字段时恢复用默认值', () {
      final legacy = {
        'id': 'old-1',
        'name': '旧服务器',
        'host': 'old.example.com',
        'port': 25565,
        'password': 'old-pass',
      };
      final srv = ServerConfig.fromJson(legacy);
      expect(srv.sshEnabled, isFalse);
      expect(srv.sshPort, 22);
      expect(srv.sshUser, '');
      expect(srv.hasSsh, isFalse);
      expect(srv.name, '旧服务器');
    });
  });
}
