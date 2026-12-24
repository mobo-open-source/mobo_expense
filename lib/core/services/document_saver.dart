import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:universal_html/html.dart' show AnchorElement;

import '../constants/keys/global_keys.dart';
import 'runtime_permission_service.dart';

/// What became of a document the user asked to download.
enum SaveOutcome {
  /// Written to Downloads (or the app's Documents folder on iOS) and handed to
  /// a viewer, which took it.
  opened,

  /// Written, but nothing on the device can open this file type. The file is
  /// still there — [DocumentSaveResult.location] says where.
  savedNoViewer,

  /// Only Android 9 and below: the user declined storage access, so there was
  /// nowhere public to write to.
  permissionDenied,

  /// Nothing was written.
  failed,
}

class DocumentSaveResult {
  const DocumentSaveResult(this.outcome, {this.location, this.error});

  final SaveOutcome outcome;

  /// Where the file ended up, phrased for the user ("Downloads/Report.xlsx").
  final String? location;

  final String? error;

  bool get isSaved =>
      outcome == SaveOutcome.opened || outcome == SaveOutcome.savedNoViewer;
}

/// Writes a generated document somewhere the user can find it again, then opens
/// it.
///
/// Exports used to land in [getApplicationSupportDirectory], which is private to
/// the app: if no installed app could open the file the download was simply
/// gone, with nothing to show for it. Every platform below writes to a location
/// the user can browse to, and the returned [DocumentSaveResult] distinguishes
/// "saved and opened" from "saved, but nothing here can open it" so the caller
/// can tell the user which happened instead of failing silently.
class DocumentSaver {
  static const MethodChannel _channel = MethodChannel(
    'com.cybrosys.mobo_expenses/file_saver',
  );

  /// Android 10, the first version where Downloads is MediaStore-only.
  static const int _androidQ = 29;

  static Future<DocumentSaveResult> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      if (kIsWeb) {
        return _saveWeb(bytes, fileName);
      }
      if (Platform.isAndroid) {
        return await _saveAndroid(bytes, fileName, mimeType);
      }
      return await _saveViaDocumentsDirectory(bytes, fileName);
    } catch (e) {
      return DocumentSaveResult(SaveOutcome.failed, error: e.toString());
    }
  }

  static DocumentSaveResult _saveWeb(Uint8List bytes, String fileName) {
    AnchorElement(
        href:
            'data:application/octet-stream;charset=utf-8;base64,${base64.encode(bytes)}',
      )
      ..setAttribute('download', fileName)
      ..click();
    return DocumentSaveResult(SaveOutcome.opened, location: fileName);
  }

  static Future<DocumentSaveResult> _saveAndroid(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    if (!await _ensureLegacyStoragePermission()) {
      return const DocumentSaveResult(SaveOutcome.permissionDenied);
    }

    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'saveAndOpen',
        {'bytes': bytes, 'fileName': fileName, 'mimeType': mimeType},
      );

      final location = result?['path'] as String? ?? fileName;
      return DocumentSaveResult(
        result?['status'] == 'opened'
            ? SaveOutcome.opened
            : SaveOutcome.savedNoViewer,
        location: location,
      );
    } on PlatformException catch (e) {
      return DocumentSaveResult(SaveOutcome.failed, error: e.message);
    } on MissingPluginException {
      // The native side is only registered in the Android app. Falling back
      // keeps the export working rather than throwing.
      return _saveViaDocumentsDirectory(bytes, fileName);
    }
  }

  /// [Permission.storage] maps to WRITE_EXTERNAL_STORAGE, which is only needed
  /// — and only grantable — up to Android 9 (API 28). From Android 10 on the
  /// save goes through MediaStore, which needs no permission; asking there is
  /// refused by the system regardless of what the user says, so prompting would
  /// only send them to a Settings page with no switch to flip. The version is
  /// read from the platform rather than assumed, and cached for the session.
  static int? _sdkInt;

  static Future<bool> _ensureLegacyStoragePermission() async {
    try {
      _sdkInt ??=
          await _channel.invokeMethod<int>('androidSdkInt') ?? _androidQ;
    } on MissingPluginException {
      // No native side to save through, so nothing here needs the permission;
      // let the caller fall through to its own fallback.
      return true;
    }
    if (_sdkInt! >= _androidQ) return true;

    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return false;

    return RuntimePermissionService.requestStoragePermission(context);
  }

  /// iOS, macOS, desktop. On iOS the Documents directory is what the Files app
  /// shows under the app's own folder, given the Info.plist keys for it.
  static Future<DocumentSaveResult> _saveViaDocumentsDirectory(
    Uint8List bytes,
    String fileName,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);

    final opened = await OpenFile.open(file.path);
    return DocumentSaveResult(
      opened.type == ResultType.done
          ? SaveOutcome.opened
          : SaveOutcome.savedNoViewer,
      location: fileName,
      error: opened.type == ResultType.done ? null : opened.message,
    );
  }
}
