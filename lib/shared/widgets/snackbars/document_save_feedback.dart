
import '../../../core/constants/keys/global_keys.dart';
import '../../../core/services/document_saver.dart';
import 'custom_snackbar.dart';

/// Tells the user what became of a document they downloaded.
///
/// Saving and opening are separate outcomes, and a device with nothing
/// installed for the file type still gets the file — so that case is reported
/// as information with the location, not as a failure. Every download in the
/// app reports through here so the wording stays consistent.
void showDocumentSaveResult(
  DocumentSaveResult result, {

  /// The extension named when nothing can open the file, e.g. '.xlsx'.
  required String fileType,

  /// What was downloaded, for the failure message, e.g. 'report'.
  required String documentName,
}) {
  final context = navigatorKey.currentContext;
  if (context == null || !context.mounted) return;

  switch (result.outcome) {
    case SaveOutcome.opened:
      CustomSnackbar.showSuccess(context, 'Saved to ${result.location}');
    case SaveOutcome.savedNoViewer:
      CustomSnackbar.showInfo(
        context,
        'Saved to ${result.location}. No app on this device can open '
        '$fileType files — install one to view it.',
      );
    case SaveOutcome.permissionDenied:
      CustomSnackbar.showWarning(
        context,
        'Storage access is needed to save the $documentName to your '
        'Downloads folder.',
      );
    case SaveOutcome.failed:
      CustomSnackbar.showError(
        context,
        'Could not save the $documentName. ${result.error ?? ''}'.trim(),
      );
  }
}

/// Reports a download that failed before anything could be saved — the fetch
/// itself, rather than the save. These used to land in an empty catch, leaving
/// the user with a loading dialog that closed onto nothing.
void showDocumentSaveFailure(String documentName, Object error) {
  final context = navigatorKey.currentContext;
  if (context == null || !context.mounted) return;

  CustomSnackbar.showError(
    context,
    'Could not download the $documentName. Please try again.',
  );
}
