import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class RuntimePermissionService {
  static Future<bool> requestMicrophonePermission(
    BuildContext context, {
    bool showRationale = true,
  }) async {
    final status = await Permission.microphone.status;

    if (status.isGranted) {
      return true;
    }

    if (status.isDenied) {
      final result = await Permission.microphone.request();
      return result.isGranted;
    }

    if (status.isPermanentlyDenied) {
      if (showRationale && context.mounted) {
        await _showPermissionDialog(
          context,
          'Microphone Permission',
          'Voice search requires microphone access. Please enable it in settings.',
        );
      }
      return false;
    }

    return false;
  }

  static Future<bool> requestCameraPermission(
    BuildContext context, {
    bool showRationale = true,
  }) async {
    final status = await Permission.camera.status;

    if (status.isGranted) {
      return true;
    }

    if (status.isDenied) {
      final result = await Permission.camera.request();
      return result.isGranted;
    }

    if (status.isPermanentlyDenied) {
      if (showRationale && context.mounted) {
        await _showPermissionDialog(
          context,
          'Camera Permission',
          'Barcode scanning requires camera access. Please enable it in settings.',
        );
      }
      return false;
    }

    return false;
  }

  /// Storage access for saving a report into the public Downloads folder.
  ///
  /// Only Android 9 and below can grant this — from Android 10 the save goes
  /// through MediaStore, which needs no permission, and [Permission.storage]
  /// there reports as permanently denied however the user answers. Callers must
  /// therefore only reach this on the versions that genuinely require it,
  /// otherwise the user is sent to a Settings screen with no switch to flip.
  static Future<bool> requestStoragePermission(
    BuildContext context, {
    bool showRationale = true,
  }) async {
    final status = await Permission.storage.status;

    if (status.isGranted) {
      return true;
    }

    if (status.isDenied) {
      final result = await Permission.storage.request();
      if (result.isGranted) {
        return true;
      }
      // A first refusal is answered in place by the caller's message rather
      // than by sending the user to Settings, which Android still allows them
      // to reconsider on the next attempt.
      if (result.isPermanentlyDenied && showRationale && context.mounted) {
        await _showPermissionDialog(
          context,
          'Storage Permission',
          'Saving reports to your Downloads folder requires storage access. '
              'Please enable it in settings.',
        );
      }
      return false;
    }

    if (status.isPermanentlyDenied) {
      if (showRationale && context.mounted) {
        await _showPermissionDialog(
          context,
          'Storage Permission',
          'Saving reports to your Downloads folder requires storage access. '
              'Please enable it in settings.',
        );
      }
      return false;
    }

    return false;
  }

  static Future<void> _showPermissionDialog(
    BuildContext context,
    String title,
    String message,
  ) async {
    final shouldOpenSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not Now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );

    if (shouldOpenSettings == true) {
      await openAppSettings();
    }
  }
}
