import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/services/music_service.dart';
import '../../core/widgets/z_widgets.dart';
import '../../providers/music_provider.dart';
import '../../providers/wallpaper_provider.dart';

/// 本地音乐页：扫描本机音频、搜索、播放控制（基于系统 MediaPlayer）。
class MusicPage extends StatefulWidget {
  const MusicPage({super.key});

  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    // 首次进入时初始化（订阅状态 + 扫描）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MusicProvider>().init();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _fmtMs(int ms) {
    final total = ms < 0 ? 0 : ms ~/ 1000;
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  String _loopLabel(int mode) => switch (mode) {
        1 => S.t('单曲循环'),
        2 => S.t('随机播放'),
        _ => S.t('列表循环'),
      };

  IconData _loopIcon(int mode) => switch (mode) {
        1 => Icons.repeat_one,
        2 => Icons.shuffle,
        _ => Icons.repeat,
      };

  @override
  Widget build(BuildContext context) {
    final mp = context.watch<MusicProvider>();
    final scheme = Theme.of(context).colorScheme;
    final hasWallpaper = context.watch<WallpaperProvider>().hasWallpaper;
    final st = ZStyle.of(context, hasWallpaper: hasWallpaper);
    final tracks = mp.tracks;
    final stt = mp.status;

    return Scaffold(
      backgroundColor: hasWallpaper ? Colors.transparent : null,
      appBar: ZAppBar(
        title: T('音乐'),
        actions: [
          IconButton(
            tooltip: S.t('重新扫描'),
            icon: const Icon(Icons.refresh),
            onPressed: mp.loading ? null : () => mp.scan(),
          ),
        ],
      ),
      body: Column(
        children: [
          // 搜索框
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _search,
              onChanged: (v) => mp.setQuery(v),
              decoration: InputDecoration(
                hintText: S.t('搜索歌曲 / 歌手 / 专辑'),
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),

          // 列表 / 权限引导 / 加载态
          Expanded(
            child: _buildBody(context, mp, st, tracks),
          ),

          // 底部播放控制条
          if (stt.index >= 0 || stt.playing)
            _buildPlayerBar(context, mp, scheme, st, tracks, stt),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    MusicProvider mp,
    ZStyle st,
    List<Track> tracks,
  ) {
    if (!mp.hasPermission) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.music_note_outlined, size: 56, color: st.subColor),
              const SizedBox(height: 16),
              Text(S.t('需要读取本地音乐权限'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                S.t('授权后可播放手机里的音乐文件'),
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: st.subColor),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => mp.requestPermission(),
                icon: const Icon(Icons.lock_open),
                label: Text(S.t('授予权限')),
              ),
            ],
          ),
        ),
      );
    }

    if (mp.loading && !mp.scanned) {
      return const Center(child: CircularProgressIndicator());
    }

    if (tracks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.library_music_outlined, size: 52, color: st.subColor),
            const SizedBox(height: 14),
            Text(
              mp.query.isNotEmpty ? S.t('没有匹配的歌曲') : S.t('未找到本地音乐'),
              style: TextStyle(color: st.subColor),
            ),
            if (mp.query.isEmpty)
              TextButton.icon(
                onPressed: () => mp.scan(),
                icon: const Icon(Icons.refresh),
                label: Text(S.t('重新扫描')),
              ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      itemCount: tracks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 2),
      itemBuilder: (context, i) {
        final t = tracks[i];
        final current = mp.isCurrent(
          mp.allTracks.indexWhere((x) => x.path == t.path),
        );
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: current
                ? kZAccent.withValues(alpha: 0.18)
                : Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Icon(
              current ? Icons.equalizer : Icons.music_note,
              size: 18,
              color: current ? kZAccent : st.subColor,
            ),
          ),
          title: Text(
            t.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: current ? FontWeight.bold : FontWeight.w500,
              color: current ? kZAccent : null,
            ),
          ),
          subtitle: Text(
            t.subTitle.isEmpty
                ? t.durationText
                : '${t.subTitle} · ${t.durationText}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: st.subColor),
          ),
          trailing: current && mp.status.playing
              ? Icon(Icons.play_arrow, color: kZAccent, size: 20)
              : null,
          onTap: () => mp.playVisible(i),
        );
      },
    );
  }

  Widget _buildPlayerBar(
    BuildContext context,
    MusicProvider mp,
    ColorScheme scheme,
    ZStyle st,
    List<Track> tracks,
    PlaybackStatus stt,
  ) {
    final title = stt.title.isNotEmpty
        ? stt.title
        : (stt.index >= 0 && stt.index < mp.allTracks.length
            ? mp.allTracks[stt.index].displayName
            : S.t('未播放'));
    final maxMs = stt.durationMs > 0 ? stt.durationMs.toDouble() : 1.0;
    final progress = (stt.positionMs / maxMs).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: kZGlass ? st.panelColor : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: st.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.album, size: 18, color: kZAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${_fmtMs(stt.positionMs)} / ${_fmtMs(stt.durationMs)}',
                style: TextStyle(fontSize: 11, color: st.subColor),
              ),
              IconButton(
                tooltip: _loopLabel(stt.loopMode),
                icon: Icon(_loopIcon(stt.loopMode), size: 18),
                onPressed: () {
                  final next = (stt.loopMode + 1) % 3;
                  mp.setLoopMode(next);
                },
                color: stt.loopMode == 0 ? st.subColor : kZAccent,
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              value: progress,
              onChanged: (v) => mp.seek((v * maxMs).toInt()),
              activeColor: kZAccent,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: const Icon(Icons.skip_previous),
                onPressed: () => mp.prev(),
              ),
              Container(
                decoration: BoxDecoration(
                  color: kZAccent,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: Icon(
                    stt.playing ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                  ),
                  onPressed: () => mp.toggle(),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.skip_next),
                onPressed: () => mp.next(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
