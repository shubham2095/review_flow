import 'dart:convert';

import 'package:file_picker/file_picker.dart';

/// A text file the person chose (a CSV or TXT).
class PickedCsv {
  const PickedCsv(this.name, this.text);

  final String name;
  final String text;
}

/// Thrown when the chosen file is bigger than [maxBytes].
class CsvTooBig implements Exception {
  const CsvTooBig();
}

const csvMaxBytes = 5 * 1024 * 1024;

/// Opens the phone's file chooser for a .csv or .txt file. Null when nothing
/// was chosen; throws [CsvTooBig] for a file over 5 MB.
Future<PickedCsv?> pickCsvFile() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['csv', 'txt'],
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.length > csvMaxBytes) throw const CsvTooBig();
  return PickedCsv(file.name, utf8.decode(bytes, allowMalformed: true));
}
