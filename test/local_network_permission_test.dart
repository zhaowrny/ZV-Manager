import 'package:flutter_test/flutter_test.dart';
import 'package:zv_manager/core/utils/local_network_permission.dart';

void main() {
  test('本地网络权限：仅局域网/本机地址触发', () {
    for (final host in [
      '127.0.0.1',
      'localhost',
      '192.168.0.8',
      '10.0.0.5',
      '172.16.1.2',
      '172.31.255.254',
      '169.254.1.1',
      '::1',
      'fe80::1',
      'fd00::1',
      'testserver',
      'nas.local',
    ]) {
      expect(LocalNetworkPermission.isLocalHost(host), isTrue, reason: host);
    }
    for (final host in [
      '8.8.8.8',
      '1.1.1.1',
      '172.32.0.1',
      '203.0.113.10',
      'api.modrinth.com',
      'minecraft.example.com',
    ]) {
      expect(LocalNetworkPermission.isLocalHost(host), isFalse, reason: host);
    }
  });
}
