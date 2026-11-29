import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../theme/app_theme.dart';
import '../theme/fonts.dart';
import '../theme/tokens.dart';

const uploadExtensions = [
  'txt', 'md', 'markdown', 'pdf', //
  'mp3', 'wav', 'm4a', 'ogg', 'flac', 'aac',
  'mp4', 'mov', 'mkv', 'webm', 'avi',
  'png', 'jpg', 'jpeg', 'webp',
];

/// Opens the browser's file picker; returns an empty list when cancelled.
Future<List<UploadSource>> pickUploads() async {
  final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: uploadExtensions);
  final out = <UploadSource>[];
  for (final f in files) {
    out.add(UploadSource(name: f.name, size: await f.length() ?? 0, open: f.readAsByteStream));
  }
  return out;
}

/// Drag-and-drop target that also opens the picker on click.
class UploadDropZone extends StatefulWidget {
  const UploadDropZone({super.key, required this.onFiles});
  final void Function(List<UploadSource>) onFiles;

  @override
  State<UploadDropZone> createState() => _UploadDropZoneState();
}

class _UploadDropZoneState extends State<UploadDropZone> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final hud = VisionHud.of(context);
    return DropTarget(
      onDragEntered: (_) => setState(() => _hovering = true),
      onDragExited: (_) => setState(() => _hovering = false),
      onDragDone: (detail) async {
        setState(() => _hovering = false);
        final files = <UploadSource>[];
        for (final f in detail.files) {
          files.add(UploadSource(name: f.name, size: await f.length(), open: f.openRead, mime: f.mimeType));
        }
        if (files.isNotEmpty) widget.onFiles(files);
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.sm),
        onTap: () async {
          final files = await pickUploads();
          if (files.isNotEmpty) widget.onFiles(files);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          decoration: BoxDecoration(
            color: _hovering ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(color: _hovering ? hud.accentHover : scheme.outlineVariant, width: _hovering ? 2 : 1),
          ),
          child: Column(
            children: [
              Icon(Icons.cloud_upload_outlined, size: 32, color: hud.accentText),
              const SizedBox(height: 10),
              Text('DROP FILES HERE OR CLICK TO BROWSE', style: hudTitle(size: 12, color: scheme.onSurface)),
              const SizedBox(height: 4),
              Text(
                'Text (.txt .md .pdf) · Audio (.mp3 .wav .m4a …) · Video (.mp4 .mov .webm …) · Images (.png .jpg .webp)',
                style: hudLabel(size: 11, color: scheme.onSurfaceVariant, spacing: 0.2),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
