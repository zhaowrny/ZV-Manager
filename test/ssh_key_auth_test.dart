import 'package:flutter_test/flutter_test.dart';
import 'package:zv_manager/core/services/ssh_auth.dart';
import 'package:zv_manager/providers/server_provider.dart';

// 仅供单元测试使用的临时 ed25519 私钥（无口令、未在任何真实环境使用）。
const _testPem = '''-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW
QyNTUxOQAAACCWFgdKTwxVmyQjDFPDGzIEi/tT0EpJi/wbs14t3zYAHQAAAJgUmSUeFJkl
HgAAAAtzc2gtZWQyNTUxOQAAACCWFgdKTwxVmyQjDFPDGzIEi/tT0EpJi/wbs14t3zYAHQ
AAAEB0ROWdg2c1Ng44oJJ0LI4qpPxGRzIvCDvZ3sW5ifc4e5YWB0pPDFWbJCMMU8MbMgSL
+1PQSkmL/BuzXi3fNgAdAAAAE3p2bWFuYWdlci10ZXN0LW9ubHkBAg==
-----END OPENSSH PRIVATE KEY-----''';

ServerConfig _server({
  SshAuthMethod method = SshAuthMethod.password,
  String key = '',
  String passphrase = '',
  String serverDir = '',
}) =>
    ServerConfig(
      id: 'test',
      name: 'test',
      host: '127.0.0.1',
      port: 25575,
      password: 'pw',
      sshEnabled: true,
      sshUser: 'root',
      sshAuthMethod: method,
      sshPrivateKey: key,
      sshPassphrase: passphrase,
      sshServerDir: serverDir,
    );

void main() {
  group('ServerConfig 私钥字段', () {
    test('JSON 往返保留认证方式与私钥', () {
      final s = _server(
        method: SshAuthMethod.privateKey,
        key: _testPem,
        passphrase: 'secret',
        serverDir: '/opt/minecraft',
      );
      final restored = ServerConfig.fromJson(s.toJson());
      expect(restored.sshAuthMethod, SshAuthMethod.privateKey);
      expect(restored.sshPrivateKey, _testPem);
      expect(restored.sshPassphrase, 'secret');
      expect(restored.sshServerDir, '/opt/minecraft');
    });

    test('旧版本存档（无新字段）反序列化回退到密码认证', () {
      final old = _server(method: SshAuthMethod.password).toJson()
        ..remove('sshAuthMethod')
        ..remove('sshPrivateKey')
        ..remove('sshPassphrase')
        ..remove('sshServerDir');
      final restored = ServerConfig.fromJson(old);
      expect(restored.sshAuthMethod, SshAuthMethod.password);
      expect(restored.sshPrivateKey, '');
      expect(restored.sshPassphrase, '');
      expect(restored.sshServerDir, '');
    });
  });

  group('sshIdentitiesFor', () {
    test('密码模式返回空身份列表（继续走密码请求）', () {
      expect(sshIdentitiesFor(_server()), isEmpty);
    });

    test('私钥模式解析出可用身份', () {
      final ids = sshIdentitiesFor(
        _server(method: SshAuthMethod.privateKey, key: _testPem),
      );
      expect(ids, isNotEmpty);
    });

    test('私钥为空时抛出可读异常', () {
      expect(
        () => sshIdentitiesFor(
          _server(method: SshAuthMethod.privateKey, key: '   '),
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains(SshAuthMessages.keyEmpty),
          ),
        ),
      );
    });

    test('无效 PEM 抛出格式错误提示', () {
      expect(
        () => sshIdentitiesFor(
          _server(
            method: SshAuthMethod.privateKey,
            key: 'not a pem at all',
          ),
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains(SshAuthMessages.keyDecodeFailed),
          ),
        ),
      );
    });
  });
}
