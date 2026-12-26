import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/text_list_codec.dart';

void main() {
  group('TextListCodec', () {
    test('reads TXT lines and removes blank entries', () {
      expect(
        TextListCodec.decode(fileName: 'items.txt', content: '\uFEFFone\n\n two \r\nthree\n'),
        ['one', 'two', 'three'],
      );
    });

    test('counts each underlined message separately and removes blank lines', () {
      expect(
        TextListCodec.decode(
          fileName: 'items.txt',
          content: 'first\n_underlined message_\n  \n\t\nlast\n',
        ),
        ['first', '_underlined message_', 'last'],
      );
    });

    test('keeps underlined messages as separate counted items', () {
      expect(
        TextListCodec.decode(
          fileName: 'underlined.txt',
          content: 'first\n__underlined message__\n\n_last item_\n',
        ),
        ['first', '__underlined message__', '_last item_'],
      );
    });

    test('reads quoted CSV cells and escaped quotes', () {
      expect(
        TextListCodec.decode(
          fileName: 'items.csv',
          content: 'alpha\r\n"with, comma"\r\n"say ""hello"""\r\n',
        ),
        ['alpha', 'with, comma', 'say "hello"'],
      );
    });

    test('reads JSON arrays and items objects', () {
      expect(
        TextListCodec.decode(fileName: 'items.json', content: '["a", 2, {"text":"c"}]'),
        ['a', '2', 'c'],
      );
      expect(
        TextListCodec.decode(fileName: 'items.json', content: '{"items":["x","y"]}'),
        ['x', 'y'],
      );
    });

    test('exports escaped CSV and round trips all supported formats', () {
      const values = ['one', 'two, with comma', 'say "hello"', 'two\nlines'];
      for (final format in ['txt', 'csv', 'json']) {
        final encoded = TextListCodec.encode(values, format: format);
        final decoded = TextListCodec.decode(
          fileName: 'list.$format',
          content: encoded,
        );
        // Plain TXT is intentionally line-delimited; embedded newlines form
        // separate entries. CSV and JSON preserve multiline values.
        final expected = format == 'txt'
            ? <String>['one', 'two, with comma', 'say "hello"', 'two', 'lines']
            : values;
        expect(decoded, expected);
      }
    });

    test('accepts 500 texts and longer lists without an artificial ceiling', () {
      expect(
        () => TextListCodec.decode(fileName: 'list.txt', content: '\n  \n'),
        throwsFormatException,
      );
      expect(
        () => TextListCodec.decode(fileName: 'list.pdf', content: 'test'),
        throwsFormatException,
      );
      final fiveHundred = List<String>.generate(500, (index) => 'item$index');
      final fiveHundredOne = List<String>.generate(501, (index) => 'item$index');
      expect(
        TextListCodec.decode(
          fileName: 'paste.txt',
          content: fiveHundred.join('\n'),
        ).length,
        500,
      );
      expect(
        TextListCodec.decode(
          fileName: 'paste.txt',
          content: fiveHundredOne.join('\n'),
        ).length,
        501,
      );
      expect(
        TextListCodec.decode(
          fileName: 'paste.json',
          content: TextListCodec.encode(fiveHundredOne, format: 'json'),
        ).length,
        501,
      );
    });
  });
}
