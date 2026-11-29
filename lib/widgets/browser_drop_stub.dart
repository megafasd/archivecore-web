import 'package:flutter/widgets.dart';

import '../api/api_client.dart';

/// Outside a browser (the Dart VM that runs the tests) there is nothing to
/// drop: the zone is just its child. See browser_drop_web.dart.
class BrowserDropTarget extends StatelessWidget {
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
  Widget build(BuildContext context) => child;
}
