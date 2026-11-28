import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../api/api_client.dart';
import '../api/models.dart';

/// Plays a stored audio or video file and can seek to a timestamp.
/// The browser streams it with Range requests from GET /media/:id.
class MediaPlayer extends StatefulWidget {
  const MediaPlayer({super.key, required this.documentId, required this.isVideo, this.startMs, this.controllerOut});

  final String documentId;
  final bool isVideo;
  final int? startMs;

  /// Lets a parent (e.g. the chunk inspector) seek the player.
  final void Function(VideoPlayerController)? controllerOut;

  @override
  State<MediaPlayer> createState() => _MediaPlayerState();
}

class _MediaPlayerState extends State<MediaPlayer> {
  late final VideoPlayerController _c;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.networkUrl(Uri.parse('$apiBase/media/${widget.documentId}'));
    _c.initialize().then((_) async {
      if (widget.startMs != null && widget.startMs! > 0) {
        await _c.seekTo(Duration(milliseconds: widget.startMs!));
      }
      widget.controllerOut?.call(_c);
      if (mounted) setState(() {});
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e);
    });
    _c.addListener(_tick);
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Text('Cannot play this file: $_error');
    if (!_c.value.isInitialized) {
      return const SizedBox(height: 48, child: Center(child: LinearProgressIndicator()));
    }
    final v = _c.value;
    final total = v.duration.inMilliseconds.toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.isVideo)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_c)),
            ),
          ),
        Row(
          children: [
            IconButton(
              icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: () => v.isPlaying ? _c.pause() : _c.play(),
            ),
            Expanded(
              child: Slider(
                value: v.position.inMilliseconds.clamp(0, total).toDouble(),
                max: total <= 0 ? 1 : total,
                onChanged: (x) => _c.seekTo(Duration(milliseconds: x.round())),
              ),
            ),
            Text('${formatMs(v.position.inMilliseconds)} / ${formatMs(v.duration.inMilliseconds)}'),
            const SizedBox(width: 8),
          ],
        ),
      ],
    );
  }
}
