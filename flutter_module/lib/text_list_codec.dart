import 'dart:convert';

/// Import/export codec for reusable text groups. A group is limited to 500 entries.
class TextListCodec {
  TextListCodec._();

  static const int maxItems = 500;

  static List<String> decode({
    required String fileName,
    required String content,
  }) {
    final normalized = content.startsWith('\uFEFF') ? content.substring(1) : content;
    final extension = fileName.split('.').last.toLowerCase().trim();
    List<String> values;

    if (extension == 'txt' || extension == 'text') {
      values = normalized.split(RegExp(r'\\r\\n|\\n|\\r'));
    } else if (extension == 'csv') {
      values = _decodeCsv(normalized);
    } else if (extension == 'json') {
      final decoded = jsonDecode(normalized);
      dynamic raw = decoded;
      if (decoded is Map) {
        raw = decoded['items'] ?? decoded['values'] ?? decoded['texts'];
      }
      if (raw is! List) {
        throw const FormatException('JSON text list must be an array or contain an items array.');
      }
      values = raw.map((item) {
        if (item is String || item is num || item is bool) return item.toString();
        if (item is Map) {
          return (item['text'] ?? item['value'] ?? item['name'] ?? '').toString();
        }
        return '';
      }).toList();
    } else {
      throw FormatException('Unsupported file type: .$extension. Choose TXT, CSV or JSON.');
    }

    final cleaned = values.map((value) => value.trim()).where((value) => value.isNotEmpty).toList();
    if (cleaned.isEmpty) {
      throw const FormatException('The selected file contains no text items.');
    }
    if (cleaned.length > maxItems) {
      throw const FormatException('A text group can contain at most 500 items.');
    }
    return cleaned;
  }

  static String encode(List<String> items, {required String format}) {
    final values = items.map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
    if (values.isEmpty) throw const FormatException('There are no text items to export.');
    if (values.length > maxItems) {
      throw const FormatException('A text group can contain at most 500 items.');
    }
    switch (format.toLowerCase()) {
      case 'txt':
        return values.join('\n') + '\n';
      case 'csv':
        return values.map(_csvField).join('\r\n') + '\r\n';
      case 'json':
        return const JsonEncoder.withIndent('  ').convert(values) + '\n';
      default:
        throw FormatException('Unsupported export format: $format');
    }
  }

  static List<String> _decodeCsv(String input) {
    final rows = <List<String>>[];
    final row = <String>[];
    final field = StringBuffer();
    var quoted = false;
    var index = 0;

    void finishField() {
      row.add(field.toString());
      field.clear();
    }

    void finishRow() {
      finishField();
      if (row.any((value) => value.trim().isNotEmpty)) {
        rows.add(List<String>.from(row));
      }
      row.clear();
    }

    while (index < input.length) {
      final char = input[index];
      if (quoted) {
        if (char == '"') {
          if (index + 1 < input.length && input[index + 1] == '"') {
            field.write('"');
            index += 1;
          } else {
            quoted = false;
          }
        } else {
          field.write(char);
        }
      } else {
        switch (char) {
          case '"':
            if (field.isEmpty) quoted = true; else field.write(char);
            break;
          case ',':
            finishField();
            break;
          case '\n':
            finishRow();
            break;
          case '\r':
            if (index + 1 < input.length && input[index + 1] == '\n') {
              index += 1;
            }
            finishRow();
            break;
          default:
            field.write(char);
        }
      }
      index += 1;
    }
    if (quoted) throw const FormatException('CSV contains an unclosed quoted field.');
    if (field.isNotEmpty || row.isNotEmpty) finishRow();
    return rows.expand((cells) => cells).toList();
  }

  static String _csvField(String value) {
    if (!value.contains(',') && !value.contains('"') &&
        !value.contains('\n') && !value.contains('\r')) {
      return value;
    }
    return '"${value.replaceAll('"', '""')}"';
  }
}
