# 打包者说明

给拿到源码包、负责出 APK 的人。维护者每次更新源码后，最新状态见 `docs/CHANGELOG.md`。

## 1. 环境

- **Flutter 3.x / Dart 3.8+**（`pubspec.yaml` 声明 `sdk: ">=3.0.0 <4.0.0"`，但依赖树中的 `flutter_lints ^6.0.0`、`flutter_local_notifications ^23.0.3`、`file_picker ^13.4.0` 等需要较新 Dart；本机 Flutter 3.24.5 / Dart 3.5.4 已知不匹配）
- Android SDK + JDK 17
- 无需联网单独拉 `dartssh2`：源码包已含 `third_party/dartssh2/`，`pubspec.yaml` 以 path 依赖引入

## 2. 构建步骤

```bash
cd zvmanager
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release
```

产物：`build/app/outputs/flutter-apk/app-release.apk`

项目自带 `.workflow/flutter-ci.yml`，可直接接入 CI（Debug APK 构建 + 分析 + 测试）。注意 CI 中 `flutter_check` 仍有历史遗留告警，见 `docs/ROADMAP.md`。

## 3. 已知坑

| 现象 | 说明 |
|------|------|
| `FilePicker.pickFile` 未定义 | 已修复为 `FilePicker.platform.pickFiles()`；若自行合并旧代码请勿回退 |
| `flutter_secure_storage` 升 v11 | 旧的 v9→v10 会自动迁移加密算法；v11 移除了旧算法，不要直接跨版本跳升 |
| 自动备份恢复后部分设置不生效 | 属预期，需重启应用；API Key 刻意不进备份 |
| Web 版无法连 RCON/SSH | 浏览器禁用 `dart:io Socket`，需 WebSocket 中转，Web 版仅作展示 |

## 4. 交付回写

出包后把 APK 版本号、构建结果告诉维护者，由维护者追加到 `docs/CHANGELOG.md` 的「最近状态」。
