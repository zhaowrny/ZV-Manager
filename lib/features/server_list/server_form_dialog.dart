import 'package:material_ui/material_ui.dart';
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
  final _formKey = GlobalKey<FormState>();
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
  late TextEditingController _sshPortCtrl;
  late TextEditingController _sshUserCtrl;
  late TextEditingController _sshPasswordCtrl;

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
        return Dialog(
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

  /// 组装并返回配置。编辑时沿用原 id，保证已有连接/缓存能对应上。
  void _submit() {
    if (!_formKey.currentState!.validate()) return;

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
      // 编辑时保留演示标记，否则保存后演示服务器会退化成真实连接
      isDemo: widget.existingServer?.isDemo ?? false,
    );

    Navigator.pop(context, server);
  }

  @override
  Widget build(BuildContext context) {
    final st = ZStyle.of(context, hasWallpaper: false);
    return AlertDialog(
      title: Text(isEditing ? '编辑服务器' : '添加服务器'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isEditing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _pickQuickTemplate,
                      icon: const Icon(Icons.flash_on_outlined, size: 18),
                      label: T('快速服务器（从模板填充）'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SegmentedButton<ServerEdition>(
                  segments: [
                    ButtonSegment(
                      value: ServerEdition.java,
                      label: T('Java 版'),
                      icon: const Icon(Icons.widgets_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: ServerEdition.bedrock,
                      label: T('基岩版'),
                      icon: const Icon(Icons.view_in_ar_outlined, size: 18),
                    ),
                  ],
                  selected: {_edition},
                  onSelectionChanged: (s) =>
                      setState(() => _edition = s.first),
                ),
              ),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                    labelText: S.t('服务器名称'), hintText: S.t('例如: 我的生存服')),
                validator: (v) => _validateRequired(v, '服务器名称'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _hostCtrl,
                decoration: InputDecoration(
                    labelText: S.t('主机地址'), hintText: S.t('IP 或域名')),
                validator: (v) => _validateRequired(v, '主机地址'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _portCtrl,
                decoration: InputDecoration(
                  labelText: _edition == ServerEdition.bedrock
                      ? S.t('RCON 桥端口')
                      : S.t('RCON 端口'),
                  hintText: _edition == ServerEdition.bedrock
                      ? S.t('默认 19130，PocketMine 常用 25575')
                      : S.t('默认 25575'),
                ),
                keyboardType: TextInputType.number,
                validator: _validatePort,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passCtrl,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: _edition == ServerEdition.bedrock
                      ? S.t('RCON 桥密码')
                      : S.t('RCON 密码'),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (v) => _validateRequired(v, 'RCON 密码'),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_edition == ServerEdition.bedrock) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bedrockPortCtrl,
                  decoration: InputDecoration(
                    labelText: S.t('基岩游戏端口（UDP）'),
                    hintText: S.t('默认 19132，用于在线状态探测'),
                  ),
                  keyboardType: TextInputType.number,
                  validator: _validatePort,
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
                TextFormField(
                  controller: _sshPortCtrl,
                  decoration: InputDecoration(
                      labelText: S.t('SSH 端口'), hintText: S.t('默认 22')),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (!_sshEnabled) return null;
                    return _validatePort(v);
                  },
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _sshUserCtrl,
                  decoration: InputDecoration(
                      labelText: S.t('SSH 用户名'), hintText: S.t('例如 root')),
                  validator: (v) =>
                      _sshEnabled ? _validateRequired(v, 'SSH 用户名') : null,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _sshPasswordCtrl,
                  obscureText: _obscureSshPassword,
                  decoration: InputDecoration(
                    labelText: S.t('SSH 密码'),
                    suffixIcon: IconButton(
                      icon: Icon(_obscureSshPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () => setState(
                          () => _obscureSshPassword = !_obscureSshPassword),
                    ),
                  ),
                  validator: (v) =>
                      _sshEnabled ? _validateRequired(v, 'SSH 密码') : null,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: T('取消')),
        FilledButton(onPressed: _submit, child: Text(isEditing ? '保存' : '添加')),
      ],
    );
  }
}
