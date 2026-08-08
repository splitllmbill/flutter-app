import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

/// Reads the text out of a PDF bank statement, on this device.
///
/// This is the only part of statement import that needs a native library, so
/// it is kept as small as it can be: bytes and a password go in, text comes
/// out, and everything that decides what the text *means* lives in
/// [StatementParser], which is pure Dart and unit tested.
///
/// The bytes and the password stay here. Nothing in this file writes to disk
/// or opens a socket — the user's statement never leaves the phone, and only
/// the expenses they confirm are ever sent.
class StatementPdfReader {
  /// The PDF is encrypted and no password was given.
  static const passwordRequired = 'password-required';

  /// A password was given and the PDF rejected it.
  static const wrongPassword = 'wrong-password';

  /// Thrown when the PDF opened but has no extractable text — a scan or a
  /// photo, where the "text" is pixels. Worth saying plainly rather than
  /// reporting zero transactions.
  static const noText = 'no-text';

  /// Extract every page's text, in order.
  ///
  /// Throws [StatementPdfException] with one of the codes above.
  static Future<String> extractText(Uint8List bytes, {String? password}) async {
    PdfDocument document;
    try {
      document = await PdfDocument.openData(
        bytes,
        // Most statements are locked; an empty first attempt costs nothing and
        // means an unprotected file opens without asking for a password.
        firstAttemptByEmptyPassword: true,
        passwordProvider: createSimplePasswordProvider(password),
        sourceName: 'statement.pdf',
      );
    } on PdfPasswordException {
      // Same exception either way; which message to show depends on whether
      // the user has actually tried a password yet.
      throw StatementPdfException(
        (password == null || password.isEmpty) ? passwordRequired : wrongPassword,
      );
    }

    try {
      final buffer = StringBuffer();
      for (final page in document.pages) {
        final text = await page.loadText();
        final pageText = text?.fullText ?? '';
        if (pageText.isEmpty) continue;
        buffer.writeln(pageText);
      }
      final all = buffer.toString();
      if (all.trim().isEmpty) throw const StatementPdfException(noText);
      return all;
    } finally {
      // Drop the decoded document — and with it the decrypted pages — as soon
      // as the text is out, whether or not that worked.
      await document.dispose();
    }
  }
}

class StatementPdfException implements Exception {
  final String code;
  const StatementPdfException(this.code);

  @override
  String toString() => 'StatementPdfException($code)';
}
