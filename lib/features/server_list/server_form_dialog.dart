import 'dart:io' show File;

import 'package:dartssh2/dartssh2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/services/ssh_auth.dart';
import '../../providers/server_provider.dart';
import '../../core/l10n/strings.dart';
import '../../core/widgets/z_widgets.dart';

/// 新增 / 编辑服务器的表单弹窗。
///
/// [existingServer] 为 null 表示新建，否则为编辑（保留原 id）。
/// 校验通过后通过 `Navigator.pop` 返回组装好的 [ServerConfig]，
/// 持久化交给调用方处理。
class ServerFormDialog extends StatefulWidget {
  final ServerConfig? existingServer;

  const ServerFormDialog({super.key, this.existingServer});

  @override
  State<ServerFormDialog> createState() => _ServerFormDialogState();
}

class _ServerFormDialogState extends State<ServerFormDialog> {
  String? _error;
  late TextEditingController _nameCtrl;
  late TextEditingController _hostCtrl;
  late TextEditingController _portCtrl;
  late TextEditingController _passCtrl;
  late TextEditingController _bedrockPortCtrl;
  ServerEdition _edition = ServerEdition.java;
  bool _obscurePassword = true;
  // SSH 可选配置（模组管理 / 终端需要）
  bool _sshEnabled = false;
  bool _obscureSshPassword = true;
  SshAuthMethod _sshAuth = SshAuthMethod.password;
  bool _obscureSshPassphrase = true;
  late TextEditingController _sshPortCtrl;
  late TextEditingController _sshUserCtrl;
  late TextEditingController _sshPasswordCtrl;
  late TextEditingController _sshPrivateKeyCtrl;
  late TextEditingController _sshPassphraseCtrl;
  late TextEditingController _sshServerDirCtrl;

  bool get isEditing => widget.existingServer != null;

  @override
  void initState() {
    super.initState();
    final s = widget.existingServer;
    _nameCtrl = TextEditingController(text: s?.name ?? '');
    _hostCtrl = TextEditingController(text: s?.host ?? '');
    _portCtrl = TextEditingController(text: s?.port.toString() ?? '25575');
    _passCtrl = TextEditingController(text: s?.password ?? '');
    _edition = s?.edition ?? ServerEdition.java;
    _bedrockPortCtrl =
        TextEditingController(text: (s?.bedrockPort ?? 19132).toString());
    _sshEnabled = s?.sshEnabled ?? false;
    _sshPortCtrl = TextEditingController(text: s?.sshPort.toString() ?? '22');
    _sshUserCtrl = TextEditingController(text: s?.sshUser ?? '');
    _sshPasswordCtrl = TextEditingController(text: s?.sshPassword ?? '');
    _sshAuth = s?.sshAuthMethod ?? SshAuthMethod.password;
    _sshPrivateKeyCtrl = TextEditingController(text: s?.sshPrivateKey ?? '');
    _sshPassphraseCtrl = TextEditingController(text: s?.sshPassphrase ?? '');
    _sshServerDirCtrl = TextEditingController(text: s?.sshServerDir ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _passCtrl.dispose();
    _bedrockPortCtrl.dispose();
    _sshPortCtrl.dispose();
    _sshUserCtrl.dispose();
    _sshPasswordCtrl.dispose();
    _sshPrivateKeyCtrl.dispose();
    _sshPassphraseCtrl.dispose();
    _sshServerDirCtrl.dispose();
    super.dispose();
  }

  String? _validateRequired(String? value, String field) {
    if (value == null || value.trim().isEmpty) return S.f('{0}不能为空', [field]);
    return null;
  }

  /// 端口校验：必须是 1-65535 的整数。
  String? _validatePort(String? value) {
    if (value == null || value.trim().isEmpty) return S.t('端口不能为空');
    final port = int.tryParse(value.trim());
    if (port == null || port < 1 || port > 65535) return S.t('端口范围 1-65535');
    return null;
  }

  /// 快速服务器模板：一键填入常见部署场景的地址与端口，
  /// 用户只需再补密码即可，省去逐项输入的麻烦。
  void _applyQuickTemplate(int kind) {
    setState(() {
      switch (kind) {
        case 0: // 本机 / 局域网
          _hostCtrl.text = '127.0.0.1';
          _portCtrl.text = '25575';
          _sshPortCtrl.text = '22';
          break;
        case 1: // 面板服常见 RCON
          _portCtrl.text = '25575';
          _sshPortCtrl.text = '22';
          break;
        case 2: // 基岩版：RCON 桥 + UDP 状态探测
          _edition = ServerEdition.bedrock;
          _portCtrl.text = '19130';
          _bedrockPortCtrl.text = '19132';
          break;
      }
    });
  }

  Future<void> _pickQuickTemplate() async {
    final kind = await showDialog<int>(
      context: context,
      builder: (ctx) {
        final st = ZStyle.of(ctx, hasWallpaper: false);
        return ZDialogSurface(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child:
                      T('快速服务器模板', style: Theme.of(ctx).textTheme.titleMedium),
                ),
                ZPanel(
                  style: st,
                  children: [
                    ZSheetRow(
                      icon: Icons.computer_outlined,
                      title: S.t('本机 / 局域网'),
                      subtitle: S.t('填充 127.0.0.1:25575'),
                      onTap: () => Navigator.pop(ctx, 0),
                    ),
                    ZDivider(style: st),
                    ZSheetRow(
                      icon: Icons.cloud_outlined,
                      title: S.t('远程面板服'),
                      subtitle: S.t('填充常用 RCON 端口 25575'),
                      onTap: () => Navigator.pop(ctx, 1),
                    ),
                    ZDivider(style: st),
                    ZSheetRow(
                      icon: Icons.view_in_ar_outlined,
                      title: S.t('基岩版（BDS / PocketMine）'),
                      subtitle: S.t('RCON 桥 19130 + UDP 状态端口 19132'),
                      onTap: () => Navigator.pop(ctx, 2),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (kind != null) _applyQuickTemplate(kind);
  }

  /// 从本地文件导入私钥（支持 OpenSSH / PKCS#1 RSA / SEC1 EC 的 PEM 文本）。
  Future<void> _importKeyFile() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || file.path == null) return;
      final text = await File(file.path!).readAsString();
      if (!mounted) return;
      setState(() {
        _sshPrivateKeyCtrl.text = text.trim();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = S.f('读取私钥文件失败：{0}', [e.toString()]));
    }
  }

  /// 组装并返回配置。编辑时沿用原 id，保证已有连接/缓存能对应上。
  String? _firstError() {
    String? checkRequired(String value, String field) =>
        _validateRequired(value, field);
    final nameErr = checkRequired(_nameCtrl.text, '服务器名称');
    if (nameErr != null) return nameErr;
    final hostErr = checkRequired(_hostCtrl.text, '主机地址');
    if (hostErr != null) return hostErr;
    final portErr = _validatePort(_portCtrl.text);
    if (portErr != null) return portErr;
    final passErr = checkRequired(_passCtrl.text, 'RCON 密码');
    if (passErr != null) return passErr;
    if (_edition == ServerEdition.bedrock) {
      final bedrockErr = _validatePort(_bedrockPortCtrl.text);
      if (bedrockErr != null) return bedrockErr;
    }
    if (_sshEnabled) {
      final sshPortErr = _validatePort(_sshPortCtrl.text);
      if (sshPortErr != null) return sshPortErr;
      final sshUserErr = checkRequired(_sshUserCtrl.text, 'SSH 用户名');
      if (sshUserErr != null) return sshUserErr;
      if (_sshAuth == SshAuthMethod.password) {
        final sshPassErr = checkRequired(_sshPasswordCtrl.text, 'SSH 密码');
        if (sshPassErr != null) return sshPassErr;
      } else {
        final keyErr = checkRequired(_sshPrivateKeyCtrl.text, 'SSH 私钥');
        if (keyErr != null) return keyErr;
        // 提交前先本地解析一次 PEM，把格式/类型问题挡在保存前。
        // 加密私钥（口令正确与否要到连接时才知道）允许保存。
        try {
          final pairs = SSHKeyPair.fromPem(
            _sshPrivateKeyCtrl.text.trim(),
            _sshPassphraseCtrl.text.isEmpty ? null : _sshPassphraseCtrl.text,
          );
          if (pairs.isEmpty) return SshAuthMessages.keyEmpty;
        } on SSHKeyDecryptError {
          // 加密私钥：口令对不对只有连接时才能验证，先放行
        } on SSHKeyDecodeError catch (e) {
          return '${SshAuthMessages.keyDecodeFailed}（${e.message}）';
        } on UnsupportedError catch (e) {
          return '${SshAuthMessages.keyUnsupported}（${e.message ?? ''}）';
        }
      }
    }
    return null;
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  void _submit() {
    final err = _firstError();
    if (err != null) {
      setState(() => _error = err);
      return;
    }

    final server = ServerConfig(
      id: isEditing
          ? widget.existingServer!.id
          : DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameCtrl.text.trim(),
      host: _hostCtrl.text.trim(),
      port: int.parse(_portCtrl.text.trim()),
      password: _passCtrl.text,
      edition: _edition,
      bedrockPort: int.tryParse(_bedrockPortCtrl.text.trim()) ?? 19132,
      sshEnabled: _sshEnabled,
      sshPort: int.tryParse(_sshPortCtrl.text.trim()) ?? 22,
      sshUser: _sshUserCtrl.text.trim(),
      sshPassword: _sshPasswordCtrl.text,
      sshAuthMethod: _sshAuth,
      sshPrivateKey: _sshPrivateKeyCtrl.text.trim(),
      sshPassphrase: _sshPassphraseCtrl.text,
      sshServerDir: _sshServerDirCtrl.text.trim(),
      // 编辑时保留演示标记，否则保存后演示服务器会退化成真实连接
      isDemo: widget.existingServer?.isDemo ?? false,
    );

    Navigator.pop(context, server);
  }

  @override
  Widget build(BuildContext context) {
    final st = ZStyle.of(context, hasWallpaper: false);
    return ZDialog(
      title: Text(isEditing ? '编辑服务器' : '添加服务器'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isEditing)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ZButton.outlineIcon(
                    onPressed: _pickQuickTemplate,
                    icon: const Icon(Icons.flash_on_outlined, size: 18),
                    label: T('快速服务器（从模板填充）'),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ZSegmentedControl<ServerEdition>(
                segments: [
                  ZSegmentOption(
                    value: ServerEdition.java,
                    label: S.t('Java 版'),
                    icon: const Icon(Icons.widgets_outlined, size: 18),
                  ),
                  ZSegmentOption(
                    value: ServerEdition.bedrock,
                    label: S.t('基岩版'),
                    icon: const Icon(Icons.view_in_ar_outlined, size: 18),
                  ),
                ],
                selected: _edition,
                onChanged: (v) => setState(() => _edition = v),
                height: 44,
              ),
            ),
            ZTextField(
              controller: _nameCtrl,
              placeholder: S.t('服务器名称（例如: 我的生存服）'),
              onChanged: _clearError,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            ZTextField(
              controller: _hostCtrl,
              placeholder: S.t('主机地址（IP 或域名）'),
              onChanged: _clearError,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            ZTextField(
              controller: _portCtrl,
              placeholder: _edition == ServerEdition.bedrock
                  ? S.t('RCON 桥端口（默认 19130，PocketMine 常用 25575）')
                  : S.t('RCON 端口（默认 25575）'),
              onChanged: _clearError,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            ZTextField(
              controller: _passCtrl,
              obscureText: _obscurePassword,
              placeholder: _edition == ServerEdition.bedrock
                  ? S.t('RCON 桥密码')
                  : S.t('RCON 密码'),
              onChanged: _clearError,
              suffixIcon: Icon(_obscurePassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined),
              onSuffixTap: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            if (_edition == ServerEdition.bedrock) ...[
              const SizedBox(height: 12),
              ZTextField(
                controller: _bedrockPortCtrl,
                placeholder: S.t('基岩游戏端口（UDP，默认 19132，用于在线状态探测）'),
                onChanged: _clearError,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  S.t('官方 BDS 不内置 RCON：在线状态通过 UDP 19132 探测；'
                      '远程命令需服务端安装 RCON 桥插件（如 PocketMine-MP 或 bedrock-rcon）。'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: 8),
            ZPanel(
              style: st,
              children: [
                ZRow(
                  style: st,
                  title: 'SSH 连接（可选）',
                  subtitle: '用于模组插件管理与远程终端',
                  trailing: ZSwitch(
                    value: _sshEnabled,
                    onChanged: (v) => setState(() => _sshEnabled = v),
                  ),
                ),
              ],
            ),
            if (_sshEnabled) ...[
              const SizedBox(height: 12),
              ZTextField(
                controller: _sshPortCtrl,
                placeholder: S.t('SSH 端口（默认 22）'),
                onChanged: _clearError,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ZTextField(
                controller: _sshUserCtrl,
                placeholder: S.t('SSH 用户名（例如 root）'),
                onChanged: _clearError,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ZTextField(
                controller: _sshServerDirCtrl,
                placeholder: S.t('服务端工作目录（可选，留空自动查找 server.properties）'),
                onChanged: _clearError,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ZSegmentedControl<SshAuthMethod>(
                segments: [
                  ZSegmentOption(
                    value: SshAuthMethod.password,
                    label: S.t('密码登录'),
                    icon: const Icon(Icons.password_outlined, size: 18),
                  ),
                  ZSegmentOption(
                    value: SshAuthMethod.privateKey,
                    label: S.t('私钥登录'),
                    icon: const Icon(Icons.key_outlined, size: 18),
                  ),
                ],
                selected: _sshAuth,
                onChanged: (v) => setState(() {
                  _sshAuth = v;
                  _error = null;
                }),
                height: 44,
              ),
              const SizedBox(height: 12),
              if (_sshAuth == SshAuthMethod.password)
                ZTextField(
                  controller: _sshPasswordCtrl,
                  obscureText: _obscureSshPassword,
                  placeholder: S.t('SSH 密码'),
                  onChanged: _clearError,
                  suffixIcon: Icon(_obscureSshPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onSuffixTap: () => setState(
                      () => _obscureSshPassword = !_obscureSshPassword),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                )
              else ...[
                ZTextField(
                  controller: _sshPrivateKeyCtrl,
                  minLines: 3,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  placeholder: S.t(
                      '私钥内容（OpenSSH / RSA / EC 的 PEM 全文，例如 ~/.ssh/id_ed25519）'),
                  onChanged: _clearError,
                  textStyle:
                      const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ZButton.outlineIcon(
                    onPressed: _importKeyFile,
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    label: Text(S.t('从文件导入私钥')),
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
                const SizedBox(height: 12),
                ZTextField(
                  controller: _sshPassphraseCtrl,
                  obscureText: _obscureSshPassphrase,
                  placeholder: S.t('私钥口令（passphrase，未加密可留空）'),
                  onChanged: _clearError,
                  suffixIcon: Icon(_obscureSshPassphrase
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onSuffixTap: () => setState(
                      () => _obscureSshPassphrase = !_obscureSshPassphrase),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        ZButton.outline(
          height: kZDialogActionHeight,
          minWidth: kZDialogActionMinWidth,
          padding: kZDialogActionPadding,
          onPressed: () => Navigator.pop(context),
          child: T('取消'),
        ),
        ZButton(
          height: kZDialogActionHeight,
          minWidth: kZDialogActionMinWidth,
          padding: kZDialogActionPadding,
          onPressed: _submit,
          child: Text(isEditing ? '保存' : '添加'),
        ),
      ],
    );
  }
}
