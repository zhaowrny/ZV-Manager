import 'package:dartssh2/dartssh2.dart';

import '../../providers/server_provider.dart';

/// 把 [ServerConfig] 的 SSH 私钥配置解析成 dartssh2 可用的身份列表。
///
/// 私钥模式返回解析出的 [SSHKeyPair] 列表；密码模式返回空列表
/// （调用方继续走 `onPasswordRequest`）。私钥格式无法识别、类型不支持
/// 或口令不正确时抛出带可读信息的 [Exception]，由页面展示给用户。
List<SSHIdentity> sshIdentitiesFor(ServerConfig server) {
  if (server.sshAuthMethod != SshAuthMethod.privateKey) return const [];
  final pem = server.sshPrivateKey.trim();
  if (pem.isEmpty) {
    throw Exception(SshAuthMessages.keyEmpty);
  }
  final passphrase = server.sshPassphrase.isEmpty ? null : server.sshPassphrase;
  try {
    final pairs = SSHKeyPair.fromPem(pem, passphrase);
    if (pairs.isEmpty) {
      throw Exception(SshAuthMessages.keyEmpty);
    }
    return List<SSHIdentity>.from(pairs);
  } on SSHKeyDecryptError {
    throw Exception(SshAuthMessages.keyDecryptFailed);
  } on SSHKeyDecodeError catch (e) {
    throw Exception('${SshAuthMessages.keyDecodeFailed}（${e.message}）');
  } on UnsupportedError catch (e) {
    throw Exception('${SshAuthMessages.keyUnsupported}（${e.message ?? ''}）');
  }
}

/// SSH 私钥相关错误文案（集中管理，便于测试与本地化替换）。
abstract final class SshAuthMessages {
  static const keyEmpty = 'SSH 私钥内容为空';
  static const keyDecryptFailed = 'SSH 私钥已加密且口令缺失或不正确';
  static const keyDecodeFailed = 'SSH 私钥格式无法识别';
  static const keyUnsupported = 'SSH 私钥类型不受支持';
}
