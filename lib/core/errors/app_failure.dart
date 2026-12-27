/// Typed failure hierarchy for PDF Karuvi.
/// Never carries raw document contents or passwords.
sealed class AppFailure implements Exception {
  const AppFailure(this.message, {this.detail});

  final String message;
  final String? detail;

  @override
  String toString() => detail == null ? message : '$message ($detail)';
}

final class CorruptOrUnsupportedPdfFailure extends AppFailure {
  const CorruptOrUnsupportedPdfFailure({
    String message = 'This file could not be opened as a valid PDF document.',
    super.detail,
  }) : super(message);
}

final class EncryptedPasswordRequiredFailure extends AppFailure {
  const EncryptedPasswordRequiredFailure({
    String message = 'This PDF is password-protected.',
    super.detail,
  }) : super(message);
}

final class InvalidPasswordFailure extends AppFailure {
  const InvalidPasswordFailure({
    String message = 'The password entered for this PDF was incorrect.',
    super.detail,
  }) : super(message);
}

final class EmptySelectionFailure extends AppFailure {
  const EmptySelectionFailure({
    String message = 'Select at least one page to continue.',
    super.detail,
  }) : super(message);
}

final class InvalidPageRangeFailure extends AppFailure {
  const InvalidPageRangeFailure(super.message, {super.detail});
}

final class InsufficientStorageFailure extends AppFailure {
  const InsufficientStorageFailure({
    String message = 'Not enough storage space to complete the export.',
    super.detail,
  }) : super(message);
}

final class FileAccessFailure extends AppFailure {
  const FileAccessFailure(super.message, {super.detail});
}

final class OverwriteInputBlockedFailure extends AppFailure {
  const OverwriteInputBlockedFailure({
    String message =
        'Cannot overwrite an input file that is currently open. Choose a different output filename.',
    super.detail,
  }) : super(message);
}

final class UnsupportedImageFormatFailure extends AppFailure {
  const UnsupportedImageFormatFailure(super.message, {super.detail});
}

final class OutputValidationFailure extends AppFailure {
  const OutputValidationFailure(super.message, {super.detail});
}

final class OperationCancelledFailure extends AppFailure {
  const OperationCancelledFailure({
    String message = 'The operation was cancelled.',
    super.detail,
  }) : super(message);
}

final class ExportAlreadyRunningFailure extends AppFailure {
  const ExportAlreadyRunningFailure({
    String message = 'Another export is already in progress. Please wait.',
    super.detail,
  }) : super(message);
}

/// Maps arbitrary IO / PDF exceptions to user-friendly [AppFailure] instances.
AppFailure mapToAppFailure(Object error) {
  if (error is AppFailure) return error;
  final text = error.toString().toLowerCase();
  if (text.contains('no space') ||
      text.contains('enospc') ||
      text.contains('disk full')) {
    return InsufficientStorageFailure(detail: error.toString());
  }
  if (text.contains('permission denied') || text.contains('eacces')) {
    return FileAccessFailure(
      'Permission denied while accessing the selected file or folder.',
      detail: error.toString(),
    );
  }
  if (text.contains('password')) {
    return EncryptedPasswordRequiredFailure(detail: error.toString());
  }
  if (text.contains('cancel')) {
    return const OperationCancelledFailure();
  }
  return FileAccessFailure(
    'An unexpected error occurred while processing the document.',
    detail: error.toString(),
  );
}
