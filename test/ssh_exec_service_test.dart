import 'package:flutter_test/flutter_test.dart';
import 'package:zv_manager/core/services/ssh_exec_service.dart';

void main() {
  group('DiskUsage.parseDf', () {
    test('解析 POSIX df -Pk 输出', () {
      const output = '''
Filesystem 1024-blocks Used Available Capacity Mounted on
/dev/sda1      20971520 8388608 12582912 40% /
tmpfs           1048576       0  1048576 0% /dev/shm
''';
      final disk = DiskUsage.parseDf(output);
      expect(disk, isNotNull);
      expect(disk!.filesystem, '/dev/sda1');
      expect(disk.totalKb, 20971520);
      expect(disk.usedKb, 8388608);
      expect(disk.availableKb, 12582912);
      expect(disk.percent, 40);
      expect(disk.mount, '/');
      expect(disk.usedText, '8.0 GB');
      expect(disk.totalText, '20.0 GB');
    });

    test('解析单行输出（df -Pk .）', () {
      final disk = DiskUsage.parseDf(
        'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
        '/dev/mapper/vg-root 52428800 44040192 8388608 84% /home/mc',
      );
      expect(disk?.percent, 84);
      expect(disk?.mount, '/home/mc');
    });

    test('异常输出返回 null', () {
      expect(DiskUsage.parseDf(''), isNull);
      expect(
          DiskUsage.parseDf('df: cannot access .: No such file or directory'),
          isNull);
      expect(
          DiskUsage.parseDf(
              'Filesystem 1024-blocks Used Available Capacity Mounted on'),
          isNull);
    });
  });
}
