import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/services/ai_service.dart';
import '../../core/widgets/z_widgets.dart';
import '../../providers/ai_provider.dart';
import '../../providers/wallpaper_provider.dart';

/// AI 助手页：与 DeepSeek 对话，帮用户分析服务器问题、生成命令等。
///
/// API Key 在「设置 → AI 助手」中填写并加密存储；未填写时此页给出引导。
class AiPage extends StatefulWidget {
  const AiPage({super.key});

  @override
  State<AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<AiPage> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send() {
    final ai = context.read<AiProvider>();
    final text = _ctrl.text.trim();
    if (text.isEmpty || ai.sending) return;
    _ctrl.clear();
    ai.send(text).then((_) => _scrollToBottom());
    _scrollToBottom();
  }

  /// 选择满血模型：V3（通用）/ R1（推理）。均为官方满血，非轻量版。
  void _pickModel(BuildContext context, AiProvider ai) {
    final st = ZStyle.of(context,
        hasWallpaper: context.read<WallpaperProvider>().hasWallpaper);
    final accent = Theme.of(context).colorScheme.primary;
    showModalBottomSheet(
      context: context,
      backgroundColor: st.panelColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(S.t('选择模型'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(S.t('均为 DeepSeek 官方满血模型，非轻量/蒸馏版'),
                  style: TextStyle(fontSize: 12, color: st.subColor)),
              const SizedBox(height: 12),
              for (final m in DeepSeekModel.values) ...[
                if (m != DeepSeekModel.values.first) ZDivider(style: st),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.bolt, color: accent),
                  title: Text(m.label,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(S.t(m.desc),
                      style: TextStyle(fontSize: 12, color: st.subColor)),
                  trailing: ai.model == m
                      ? Icon(Icons.check_circle, color: accent)
                      : null,
                  onTap: () {
                    ai.setModel(m);
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiProvider>();
    final scheme = Theme.of(context).colorScheme;
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;

    return Scaffold(
      backgroundColor: hasWallpaper ? Colors.transparent : null,
      appBar: ZAppBar(
        title: T('AI 助手'),
        actions: [
          // 满血模型标识 + 切换（默认满血 V3，可选满血 R1 推理版）
          TextButton.icon(
            onPressed: () => _pickModel(context, ai),
            icon: const Icon(Icons.bolt_outlined, size: 17),
            label: Text(
              ai.model.label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            style: TextButton.styleFrom(
                foregroundColor: scheme.primary,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 10)),
          ),
          IconButton(
            tooltip: S.t('清空对话'),
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed:
                ai.messages.isEmpty ? null : () => ai.clearConversation(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!ai.hasApiKey)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ZPanel(
                style: ZStyle.of(context, hasWallpaper: hasWallpaper),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.key_outlined, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            S.t('请先在「设置 → AI 助手」填写 DeepSeek API Key'),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ai.messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.smart_toy_outlined,
                              size: 56, color: scheme.primary.withValues(alpha: 0.6)),
                          const SizedBox(height: 16),
                          Text(
                            S.t('服务器管理助手'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            S.t('问我 RCON 命令、模组依赖、性能优化等问题'),
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: ai.messages.length,
                    itemBuilder: (context, i) {
                      final m = ai.messages[i];
                      final isUser = m.role == 'user';
                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(
                            // 宽屏/平板限制气泡最大宽度，避免一行文字过长
                            maxWidth: (MediaQuery.sizeOf(context).width * 0.82)
                                .clamp(0.0, 720.0),
                          ),
                          decoration: BoxDecoration(
                            color: isUser
                                ? scheme.primaryContainer
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(isUser ? 16 : 4),
                              bottomRight: Radius.circular(isUser ? 4 : 16),
                            ),
                          ),
                          child: Text(
                            m.content,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: isUser
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (ai.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                '${S.t('发送失败')}：${ai.error}',
                style: TextStyle(color: scheme.error, fontSize: 12),
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: S.t('输入问题…'),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ai.sending
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton.filled(
                          onPressed: _send,
                          icon: const Icon(Icons.send),
                        ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
