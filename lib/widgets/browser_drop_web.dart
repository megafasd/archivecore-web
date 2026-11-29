import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../api/api_client.dart';

/// Read in slices, so a large video is never held in memory whole.
const _sliceBytes = 1 << 20;

/// Files dropped from the operating system onto [child], read from the
/// browser's `dataTransfer.files`.
///
/// Replaces desktop_drop 0.8, whose web listener called
/// `webkitGetAsEntry()!` on every dropped item: a drag of text or a link threw,
/// left the zone highlighted, and a drag of a file *with* a link (an image or
/// attachment dragged out of a browser or mail client) uploaded nothing.
/// `dataTransfer.files` lists the files of any drag. (0.9 fixes it, but needs
/// Flutter 3.47.)
///
/// Only drags that carry files highlight the zone. A file dropped anywhere
/// else on the page is swallowed rather than opened in the tab.
class BrowserDropTarget extends StatefulWidget {
  const BrowserDropTarget({
    super.key,
    required this.child,
    required this.onHover,
    required this.onFiles,
  });
  final Widget child;
  final ValueChanged<bool> onHover;
  final ValueChanged<List<UploadSource>> onFiles;

  @override
  State<BrowserDropTarget> createState() => _BrowserDropTargetState();
}

class _BrowserDropTargetState extends State<BrowserDropTarget> {
  final _key = GlobalKey();
  final _subs = <StreamSubscription<web.Event>>[];
  bool _hover = false;

  /// package:web types some drag streams as MouseEvent; these are DragEvents.
  void _on(String type, void Function(web.DragEvent) handle) =>
      _subs.add(web.EventStreamProvider<web.Event>(type).forTarget(web.document).listen((e) => handle(e as web.DragEvent)));

  @override
  void initState() {
    super.initState();
    _on('dragover', _over);
    _on('drop', _drop);
    _on('dragleave', _leave);
    _on('dragend', (_) => _setHover(false));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  bool _carriesFiles(web.DragEvent e) {
    final types = e.dataTransfer?.types.toDart ?? const <JSString>[];
    return types.any((t) => t.toDart == 'Files');
  }

  /// Whether the pointer is over this zone (CSS pixels are Flutter's logical pixels).
  bool _inside(web.DragEvent e) {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return false;
    final local = box.globalToLocal(Offset(e.clientX.toDouble(), e.clientY.toDouble()));
    return box.paintBounds.contains(local);
  }

  void _setHover(bool on) {
    if (_hover == on || !mounted) return;
    _hover = on;
    widget.onHover(on);
  }

  void _over(web.DragEvent e) {
    if (!_carriesFiles(e)) return _setHover(false);
    e.preventDefault(); // lets the drop happen, here or swallowed elsewhere
    _setHover(_inside(e));
  }

  void _leave(web.DragEvent e) {
    // Leaving the window reports (0, 0); leaving the zone is caught by dragover.
    if (e.clientX == 0 && e.clientY == 0) _setHover(false);
  }

  void _drop(web.DragEvent e) {
    if (!_carriesFiles(e)) return _setHover(false);
    e.preventDefault();
    final inside = _inside(e);
    _setHover(false);
    if (!inside) return;
    final list = e.dataTransfer?.files;
    if (list == null) return;
    final files = <UploadSource>[
      for (var i = 0; i < list.length; i++)
        if (list.item(i) case final f?) _source(f),
    ];
    if (files.isNotEmpty) widget.onFiles(files);
  }

  UploadSource _source(web.File f) => UploadSource(
    name: f.name,
    size: f.size,
    mime: f.type.isEmpty ? null : f.type,
    open: () async* {
      for (var at = 0; at < f.size; at += _sliceBytes) {
        final buf = await f.slice(at, at + _sliceBytes).arrayBuffer().toDart;
        yield Uint8List.view(buf.toDart);
      }
    },
  );

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _key, child: widget.child);
}
