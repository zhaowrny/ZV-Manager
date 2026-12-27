# ZV Manager 更新日志

> 每次增量改动都会追加一行，格式：`日期 | 版本 | 改动 | 影响文件 | 验证状态`。
> 打包者只需看最新一条即可确认当前源码包状态。

## 最新状态

| 项目 | 值 |
|------|-----|
| 版本 | `3.0.0+26` |
| 最近改动日期 | 2026-12-26（v3.0 基岩版支持） |
| 最近源码包 | `zvmanager_v3.0.0_bedrock.zip` |
| 静态分析 | `dart analyze` 针对本轮改动文件 No issues found |
| APK 实编译 | 未在本沙箱执行，交由打包者 CI/本地验证 |

## 记录

| 日期 | 版本 | 改动 | 影响文件 | 验证 |
|------|------|------|----------|------|
| 2026-12-26 | 3.0.0+26 | **v3.0 基岩版管理**：`ServerConfig` 新增 `edition`（java/bedrock）与 `bedrockPort`（默认 19132）并兼容旧存档；实现 RakNet UDP Unconnected Ping 状态探测；`RconProvider.checkStatus` 基岩分支；基岩命令适配（`whitelist→allowlist`、`list uuids→list`）与专用预设/补全；表单版本选择与基岩模板、卡片「基岩」徽标、玩家管理适配；README 增加使用说明 | `lib/providers/server_provider.dart`、`lib/core/utils/bedrock_ping.dart`、`lib/core/utils/bedrock_commands.dart`、`lib/providers/rcon_provider.dart`、`lib/features/server_list/*`、`lib/features/console/console_page.dart`、`lib/features/player_management/*`、`lib/features/shell/main_shell.dart`、`pubspec.yaml`、`README.md` | 全部 13 个改动文件 `dart analyze` 通过（仅 3 条历史 info）；打包脚本校验通过；未实编译 APK、未连真实基岩服验证 |
| 2026-12-26 | 2.8.0+25 | 周期迭代第 1 轮：`FilePicker` 选择视频 / 上传 jar 增加 try/catch 与取消时的可见提示（SnackBar），消除「点了没反应」；核实「备份恢复后重启生效提示」已存在并移出 ROADMAP | `lib/features/settings/settings_page.dart`、`lib/features/mod_manager/mod_list_page.dart`、`docs/ROADMAP.md` | 两处改动文件 `dart analyze` No issues found；APK 未实编译 |
| 2026-12-26 | 2.8.0+25 | **建立持续迭代与交付机制**：更新日志、迭代清单、打包者说明、一键源码打包脚本（自动读版本、排除缓存、校验无旧 API 残留），README 追加入口 | `docs/CHANGELOG.md`、`docs/ROADMAP.md`、`docs/BUILD_GUIDE.md`、`scripts/package_source.sh`、`README.md` | 脚本实跑打包成功，包内文件与旧 API 校验通过 |
| 2026-12-20 | 2.8.0+25 | **修复两处 FilePicker 编译错误**：`file_picker ^13.4.0` 已移除 1.x 的静态 `FilePicker.pickFile()`，改为 `FilePicker.platform.pickFiles()` 并取 `result.files.single.path`，补充 null/空列表保护 | `lib/features/settings/settings_page.dart`、`lib/features/mod_manager/mod_list_page.dart` | `dart analyze` 通过；已重新打包源码并校验包内无旧 API 残留 |
| 2026-12-11 | 2.8.0+25 | 加入自动备份：每日首次使用静默备份、服务器变更后 debounce 2 秒备份、本地滚动保留 5 份、一键恢复；API Key 不参与备份防泄露 | `lib/core/services/backup_service.dart`、`lib/features/settings/backup_page.dart`、`lib/main.dart`、`lib/providers/server_provider.dart`、`test/backup_service_test.dart` | Python 等价契约验证 4 项通过；Dart 测试未在此环境执行 |
| 2026-12-03 | 2.7.0 | 液态玻璃重做（真实镜面高光/色散描边/厚度暗边/流动高光）、本地音乐播放器、服务器卡片重做、导航播放指示、平板横屏适配 | `lib/core/widgets/liquid_glass.dart`、`lib/core/services/music_service.dart`、`lib/features/server_list/server_card.dart`、`lib/features/shell/main_shell.dart`、Android `MusicEngine.kt` | 7 张界面图基于真实源码渲染，34 秒功能展示视频已产出 |
| 2026-12-02 | 2.4.0+ | DeepSeek 满血模型（`deepseek-chat` / `deepseek-reasoner`）、启动器拉起、快速服务器、光晕、自定义主题、性能优化 | `lib/core/services/ai_service.dart`、`lib/providers/ai_provider.dart`、`lib/features/ai/ai_page.dart` 等 | — |
| 2026-11-30 | 2.4.0 | 多主题配色、胶囊开关式选项、爱发电与 QQ 群入口、定时轮询与系统通知 | `lib/features/settings/`、README | — |

## 维护约定

- **改代码必记本文件**：版本号、改动摘要、影响文件、验证方式，一条不落。
- **验证状态写实话**：静态分析通过 ≠ APK 编译通过，没跑就写没跑。
- **打包前更新「最近源码包」**：与 `scripts/package_source.sh` 产出的文件名保持一致。
- **新增候选想法**：写到 `docs/ROADMAP.md`，不要在未实现时写进本文件。
