import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'screenshot_rows.dart';

/// Reads bank-app screenshots on the phone (Google ML Kit text recognition:
/// offline, the pictures never leave the phone) into rows for
/// parseScreenshotRows. Screenshots are kept in the order given, with a blank
/// row between them.
Future<List<String>> screenshotRows(List<String> paths) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final rows = <String>[];
    for (final path in paths) {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      final boxes = <TextBox>[
        for (final block in result.blocks)
          for (final line in block.lines)
            (
              text: line.text,
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              right: line.boundingBox.right,
              bottom: line.boundingBox.bottom,
            ),
      ];
      if (rows.isNotEmpty) rows.add('');
      rows.addAll(rowsFromBoxes(boxes));
    }
    return rows;
  } finally {
    await recognizer.close();
  }
}
