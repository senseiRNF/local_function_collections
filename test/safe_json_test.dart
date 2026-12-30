import 'package:flutter_test/flutter_test.dart';
import 'package:local_function_collections/local_function_collections.dart';

void main() {
  setUp(() {
    SafeJson.onError = null;
  });

  tearDown(() {
    SafeJson.onError = null;
  });

  group('findKey & envelope lookup', () {
    test('prefers direct root keys over nested wrapper keys', () {
      final json = <String, dynamic>{
        'id': 1,
        'data': {'id': 2, 'name': 'wrapped'},
      };

      expect(json.findKey(['id']), 1);
      expect(json.findKey(['name']), 'wrapped');
    });

    test(
      'ignores child entity collisions unless searchArbitraryMaps is true',
      () {
        final json = <String, dynamic>{
          'id': null,
          'author': {'id': 99, 'name': 'Alice'},
        };

        expect(json.findKey(['id']), isNull);
        expect(json.findKey(['id'], searchArbitraryMaps: true), 99);
      },
    );

    test('enforces maxDepth and handles cyclic maps safely', () {
      final deep = <String, dynamic>{
        'data': {
          'user': {'id': 42},
        },
      };

      expect(deep.findKey(['id'], maxDepth: 1), isNull);
      expect(deep.findKey(['id'], maxDepth: 2), 42);

      final cyclic = <String, dynamic>{};
      cyclic['self'] = cyclic;
      cyclic['data'] = cyclic;

      expect(
        cyclic.findKey(['missing'], maxDepth: 50, searchArbitraryMaps: true),
        isNull,
      );
    });
  });

  group('Numeric & boolean coercion', () {
    test('parseInt handles rounding modes and rejects NaN/Infinity', () {
      expect(SafeJson.parseInt('123.85', mode: SafeIntMode.truncate), 123);
      expect(SafeJson.parseInt('123.85', mode: SafeIntMode.round), 124);
      expect(SafeJson.parseInt('123.0', mode: SafeIntMode.exact), 123);
      expect(
        SafeJson.parseInt('123.85', defaultValue: -1, mode: SafeIntMode.exact),
        -1,
      );

      expect(SafeJson.parseInt(double.nan, defaultValue: -1), -1);
      expect(SafeJson.parseInt(double.infinity, defaultValue: -1), -1);
      expect(SafeJson.parseInt('-Infinity', defaultValue: -1), -1);
    });

    test(
      'parseBool handles standard literals and allowSingleLetter: false',
      () {
        expect(SafeJson.parseBool('true'), isTrue);
        expect(SafeJson.parseBool('1'), isTrue);
        expect(SafeJson.parseBool('false'), isFalse);
        expect(SafeJson.parseBool('0'), isFalse);

        expect(SafeJson.parseBool('n'), isFalse);
        expect(SafeJson.parseBool('n', allowSingleLetter: false), isNull);
      },
    );
  });

  group('Collections & observability', () {
    test(
      'optList skips invalid items when strict is false and throws when true',
      () {
        final raw = [
          {'id': 1},
          'not_a_map',
          {'missing_id': true},
        ];

        final lenient = SafeJson.optList<int>(raw, (json) {
          if (!json.containsKey('id')) throw StateError('missing id');
          return json['id'] as int;
        });
        expect(lenient, [1]);

        expect(
          () => SafeJson.optList<int>(
            raw,
            (json) => json['id'] as int,
            strict: true,
          ),
          throwsFormatException,
        );
      },
    );

    test('parsePrimitiveList<int?> preserves null and coerces valid items', () {
      final result = SafeJson.parsePrimitiveList<int?>(['10', 20, null, 'bad']);
      expect(result, [10, 20, null]);
    });

    test('per-call onError overrides global SafeJson.onError', () {
      final globalErrors = <SafeJsonError>[];
      final localErrors = <SafeJsonError>[];
      SafeJson.onError = globalErrors.add;

      final items = SafeJson.optList<int>(
        ['bad_item'],
        (json) => json['id'] as int,
        onError: localErrors.add,
      );

      expect(items, isEmpty);
      expect(localErrors, hasLength(1));
      expect(globalErrors, isEmpty);

      SafeJson.parseInt('not_an_int');
      expect(globalErrors, hasLength(1));
    });
  });
}
