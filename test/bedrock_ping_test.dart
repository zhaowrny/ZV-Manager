import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:zv_manager/core/utils/bedrock_ping.dart';

void main() {
  group('RakNet Unconnected Ping / Pong', () {
    test('构造的 Ping 包结构正确', () {
      final packet = BedrockPing.buildPingPacket(timeMs: 123456);
      expect(packet.length, 33);
      expect(packet[0], 0x01);
      expect(ByteData.sublistView(packet, 1, 9).getInt64(0), 123456);
      expect(packet.sublist(9, 25), BedrockPing.magic);
    });

    test('解析 MCPE 与 MCPEDL Pong 字符串', () {
      const mcpe =
          'MCPE|My Survival|685|1.21.60|3|20|987654321|World|Survival|0|19132|19132';
      final p = parseBedrockPong(mcpe, latencyMs: 42)!;
      expect(p.online, isTrue);
      expect(p.serverName, 'My Survival');
      expect(p.version, '1.21.60');
      expect(p.playerCount, 3);
      expect(p.maxPlayers, 20);
      expect(p.gameMode, 'Survival');
      expect(p.latencyMs, 42);

      const mcpdl =
          'MCPEDL|DL Server|685|1.21.60|1|10|1|World|Creative|1|19132|19132|extra';
      final dl = parseBedrockPong(mcpdl)!;
      expect(dl.playerCount, 1);
      expect(dl.maxPlayers, 10);
    });

    test('解析 UDP 数据报并拒绝非法包', () {
      const payload =
          'MCPE|My Survival|685|1.21.60|3|20|987654321|World|Survival|0|19132|19132';
      final bytes = utf8.encode(payload);
      final pong = Uint8List(35 + bytes.length);
      pong[0] = 0x1C;
      for (var i = 0; i < BedrockPing.magic.length; i++) {
        pong[17 + i] = BedrockPing.magic[i];
      }
      ByteData.sublistView(pong, 33, 35).setUint16(0, bytes.length);
      pong.setRange(35, pong.length, bytes);

      expect(BedrockPing.parsePongPayload(pong), payload);
      expect(BedrockPing.parsePongPayload(Uint8List(40)), isNull);
      expect(parseBedrockPong('INVALID|payload'), isNull);
    });
  });
}
