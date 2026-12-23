import 'dart:io';

import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/web_download.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const String kExcelMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Triggers browser download on web or writes to a temporary file and opens
/// the native share sheet on mobile/desktop.
Future<void> exportFileBytes({
  required BuildContext context,
  required List<int> bytes,
  required String filename,
  required String mimeType,
  String? shareText,
}) async {
  if (kIsWeb) {
    triggerBrowserDownload(bytes, filename, mimeType);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Downloaded $filename')),
      );
    }
    return;
  }

  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;

  try {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: filename)],
        text: shareText ?? filename,
        sharePositionOrigin: origin,
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyErrorMessage(e))),
      );
    }
  }
}
