/// Rounding or validation strategy used by [SafeJson.parseInt] / [SafeJson.optInt].
enum SafeIntMode {
  /// Truncates fractional numbers toward zero (e.g., `123.85` -> `123`).
  truncate,

  /// Rounds to the nearest integer (e.g., `123.85` -> `124`).
  round,

  /// Rounds toward negative infinity (e.g., `-1.2` -> `-2`).
  floor,

  /// Rounds toward positive infinity (e.g., `1.2` -> `2`).
  ceil,

  /// Rejects non-whole fractional values and returns the default value instead.
  exact,
}

/// Diagnostic details emitted when [SafeJson] skips or coerces unexpected input.
class SafeJsonError {
  /// Creates a diagnostic record for a [SafeJson] parsing or mapping failure.
  const SafeJsonError({
    required this.error,
    required this.stackTrace,
    this.context,
    this.rawValue,
  });

  /// The underlying error or exception object.
  final Object error;

  /// Stack trace captured when the issue was detected.
  final StackTrace stackTrace;

  /// Optional method or field path describing where the issue occurred.
  final String? context;

  /// Optional offending raw input value.
  final dynamic rawValue;

  @override
  String toString() =>
      'SafeJsonError(context: $context, error: $error, rawValue: $rawValue)';
}

/// Callback signature for observing non-fatal [SafeJson] parsing anomalies.
typedef SafeJsonErrorCallback = void Function(SafeJsonError error);

/// A utility class for safely parsing and casting dynamic JSON values.
///
/// Handles common backend response inconsistencies such as numbers delivered
/// as strings, double/int mismatches, boolean flags encoded as integers or strings,
/// null safety issues, and loosely typed collections.
class SafeJson {
  SafeJson._();

  // Exact IEEE-754 bounds for 64-bit signed integers: [-2^63, 2^63).
  static const double _minInt64AsDouble = -9223372036854775808.0;
  static const double _maxInt64ExclusiveAsDouble = 9223372036854775808.0;

  /// Optional global observer invoked when a non-fatal parsing or mapping
  /// anomaly is encountered (e.g., schema drift in [optList], non-finite numbers,
  /// or precision loss during [optInt] truncation).
  static SafeJsonErrorCallback? onError;

  /// Default common JSON wrapper keys checked during recursive key lookup.
  static const List<String> defaultWrappers = [
    'data',
    'user',
    'result',
    'results',
    'payload',
    'attributes',
    'response',
    'item',
    'items',
    'details',
    'detail',
    'body',
    'content',
  ];

  static final Set<String> _defaultWrapperSet = Set<String>.unmodifiable(
    defaultWrappers,
  );

  static void _reportError(
    Object error, {
    StackTrace? stackTrace,
    SafeJsonErrorCallback? localOnError,
    String? context,
    dynamic rawValue,
  }) {
    final callback = localOnError ?? onError;
    if (callback == null) return;
    callback(
      SafeJsonError(
        error: error,
        stackTrace: stackTrace ?? StackTrace.current,
        context: context,
        rawValue: rawValue,
      ),
    );
  }

  /// Safely converts [value] to a [String].
  ///
  /// * Returns [defaultValue] if [value] is `null`.
  /// * Returns [value] if it is already a [String].
  /// * For other types (e.g., [num], [bool], [Object]), calls `toString()`.
  ///   Use [parseString] with `allowNonPrimitives: false` to reject collections
  ///   and custom objects.
  ///
  /// Example:
  /// ```dart
  /// SafeJson.optString(123); // '123'
  /// SafeJson.optString(null, 'default'); // 'default'
  /// ```
  static String? optString(dynamic value, [String? defaultValue]) =>
      parseString(value, defaultValue: defaultValue);

  /// Configurable variant of [optString] supporting [allowNonPrimitives] and
  /// [onError] diagnostics.
  static String? parseString(
    dynamic value, {
    String? defaultValue,
    bool allowNonPrimitives = true,
    SafeJsonErrorCallback? onError,
  }) {
    if (value == null) return defaultValue;
    if (value is String) return value;
    if (!allowNonPrimitives && value is! num && value is! bool) {
      _reportError(
        FormatException(
          'Expected String or primitive, got ${value.runtimeType}',
        ),
        localOnError: onError,
        context: 'SafeJson.parseString',
        rawValue: value,
      );
      return defaultValue;
    }
    return value.toString();
  }

  /// Safely converts [value] to an [int].
  ///
  /// * Returns [defaultValue] if [value] is `null`, non-finite, out of 64-bit
  ///   integer range, or cannot be parsed.
  /// * Handles [int], [double] (truncated toward zero by default), and [bool]
  ///   (`1` or `0`).
  /// * Handles [String] numbers, including floating-point strings like `"123.0"`.
  ///
  /// Note: Do not use default truncation for monetary or high-precision values;
  /// use [parseInt] with [SafeIntMode.exact], [optDouble], or integer minor units.
  static int? optInt(dynamic value, [int? defaultValue]) =>
      parseInt(value, defaultValue: defaultValue);

  /// Configurable variant of [optInt] supporting [SafeIntMode] and [onError]
  /// diagnostics.
  static int? parseInt(
    dynamic value, {
    int? defaultValue,
    SafeIntMode mode = SafeIntMode.truncate,
    SafeJsonErrorCallback? onError,
  }) {
    if (value == null) return defaultValue;
    if (value is int) return value;
    if (value is bool) return value ? 1 : 0;

    if (value is double) {
      return _convertFiniteDoubleToInt(
        value,
        defaultValue: defaultValue,
        mode: mode,
        rawValue: value,
        onError: onError,
      );
    }

    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        final parsedInt = int.tryParse(trimmed);
        if (parsedInt != null) return parsedInt;

        final parsedDouble = double.tryParse(trimmed);
        if (parsedDouble != null) {
          return _convertFiniteDoubleToInt(
            parsedDouble,
            defaultValue: defaultValue,
            mode: mode,
            rawValue: value,
            onError: onError,
          );
        }
      }
    }

    _reportError(
      FormatException('Unable to parse int from ${value.runtimeType}'),
      localOnError: onError,
      context: 'SafeJson.parseInt',
      rawValue: value,
    );
    return defaultValue;
  }

  static int? _convertFiniteDoubleToInt(
    double number, {
    required int? defaultValue,
    required SafeIntMode mode,
    required dynamic rawValue,
    SafeJsonErrorCallback? onError,
  }) {
    if (!number.isFinite ||
        number < _minInt64AsDouble ||
        number >= _maxInt64ExclusiveAsDouble) {
      _reportError(
        RangeError('Numeric value out of finite int64 range: $number'),
        localOnError: onError,
        context: 'SafeJson.parseInt',
        rawValue: rawValue,
      );
      return defaultValue;
    }

    final hasFraction = number % 1 != 0;
    if (hasFraction) {
      if (mode == SafeIntMode.exact) {
        _reportError(
          FormatException(
            'Fractional number rejected in SafeIntMode.exact: $number',
          ),
          localOnError: onError,
          context: 'SafeJson.parseInt',
          rawValue: rawValue,
        );
        return defaultValue;
      }

      if (mode == SafeIntMode.truncate) {
        _reportError(
          FormatException('Fractional number truncated to int: $number'),
          localOnError: onError,
          context: 'SafeJson.parseInt',
          rawValue: rawValue,
        );
      }
    }

    final double adjusted = switch (mode) {
      SafeIntMode.truncate => number.truncateToDouble(),
      SafeIntMode.round => number.roundToDouble(),
      SafeIntMode.floor => number.floorToDouble(),
      SafeIntMode.ceil => number.ceilToDouble(),
      SafeIntMode.exact => number,
    };

    if (!adjusted.isFinite ||
        adjusted < _minInt64AsDouble ||
        adjusted >= _maxInt64ExclusiveAsDouble) {
      _reportError(
        RangeError('Adjusted numeric value out of int64 range: $adjusted'),
        localOnError: onError,
        context: 'SafeJson.parseInt',
        rawValue: rawValue,
      );
      return defaultValue;
    }

    return adjusted.toInt();
  }

  /// Safely converts [value] to a finite [double].
  ///
  /// * Returns [defaultValue] if [value] is `null`, non-finite (`NaN`,
  ///   `Infinity`, `-Infinity`), or cannot be parsed.
  /// * Handles [double], [int], and [bool] (`1.0` or `0.0`).
  /// * Handles numeric [String] values.
  static double? optDouble(dynamic value, [double? defaultValue]) =>
      parseDouble(value, defaultValue: defaultValue);

  /// Configurable variant of [optDouble] supporting [allowNonFinite] and
  /// [onError] diagnostics.
  static double? parseDouble(
    dynamic value, {
    double? defaultValue,
    bool allowNonFinite = false,
    SafeJsonErrorCallback? onError,
  }) {
    if (value == null) return defaultValue;
    if (value is bool) return value ? 1.0 : 0.0;

    if (value is num) {
      final result = value.toDouble();
      if (!result.isFinite && !allowNonFinite) {
        _reportError(
          RangeError('Non-finite double rejected: $result'),
          localOnError: onError,
          context: 'SafeJson.parseDouble',
          rawValue: value,
        );
        return defaultValue;
      }
      return result;
    }

    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        final parsed = double.tryParse(trimmed);
        if (parsed != null) {
          if (!parsed.isFinite && !allowNonFinite) {
            _reportError(
              RangeError('Non-finite double string rejected: $trimmed'),
              localOnError: onError,
              context: 'SafeJson.parseDouble',
              rawValue: value,
            );
            return defaultValue;
          }
          return parsed;
        }
      }
    }

    _reportError(
      FormatException('Unable to parse double from ${value.runtimeType}'),
      localOnError: onError,
      context: 'SafeJson.parseDouble',
      rawValue: value,
    );
    return defaultValue;
  }

  /// Safely converts [value] to a finite [num], preserving [int] values when
  /// possible.
  static num? optNum(dynamic value, [num? defaultValue]) =>
      parseNum(value, defaultValue: defaultValue);

  /// Configurable variant of [optNum] supporting [allowNonFinite] and
  /// [onError] diagnostics.
  static num? parseNum(
    dynamic value, {
    num? defaultValue,
    bool allowNonFinite = false,
    SafeJsonErrorCallback? onError,
  }) {
    if (value == null) return defaultValue;
    if (value is bool) return value ? 1 : 0;

    if (value is num) {
      if (!value.isFinite && !allowNonFinite) {
        _reportError(
          RangeError('Non-finite num rejected: $value'),
          localOnError: onError,
          context: 'SafeJson.parseNum',
          rawValue: value,
        );
        return defaultValue;
      }
      return value;
    }

    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        final parsedInt = int.tryParse(trimmed);
        if (parsedInt != null) return parsedInt;

        final parsedDouble = double.tryParse(trimmed);
        if (parsedDouble != null) {
          if (!parsedDouble.isFinite && !allowNonFinite) {
            _reportError(
              RangeError('Non-finite num string rejected: $trimmed'),
              localOnError: onError,
              context: 'SafeJson.parseNum',
              rawValue: value,
            );
            return defaultValue;
          }
          return parsedDouble;
        }
      }
    }

    _reportError(
      FormatException('Unable to parse num from ${value.runtimeType}'),
      localOnError: onError,
      context: 'SafeJson.parseNum',
      rawValue: value,
    );
    return defaultValue;
  }

  /// Safely converts [value] to a [bool].
  ///
  /// * Returns [defaultValue] if [value] is `null`, non-finite, or unrecognized.
  /// * Directly returns [value] if it is already a [bool].
  /// * Handles finite [num] where `0` is `false` and non-zero is `true`.
  /// * Handles `'true'`, `'false'`, `'1'`, `'0'`, `'yes'`, `'no'`, and
  ///   single-letter `'y'`, `'n'`, `'t'`, `'f'`. Use [parseBool] with
  ///   `allowSingleLetter: false` when single-letter codes represent domain
  ///   enums (e.g., gender or status flags).
  static bool? optBool(dynamic value, [bool? defaultValue]) =>
      parseBool(value, defaultValue: defaultValue);

  /// Configurable variant of [optBool] supporting [allowSingleLetter] and
  /// [onError] diagnostics.
  static bool? parseBool(
    dynamic value, {
    bool? defaultValue,
    bool allowSingleLetter = true,
    SafeJsonErrorCallback? onError,
  }) {
    if (value == null) return defaultValue;
    if (value is bool) return value;

    if (value is num) {
      if (!value.isFinite) {
        _reportError(
          RangeError('Non-finite num rejected for bool: $value'),
          localOnError: onError,
          context: 'SafeJson.parseBool',
          rawValue: value,
        );
        return defaultValue;
      }
      return value != 0;
    }

    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
        return true;
      }
      if (normalized == 'false' || normalized == '0' || normalized == 'no') {
        return false;
      }
      if (allowSingleLetter) {
        if (normalized == 'y' || normalized == 't') return true;
        if (normalized == 'n' || normalized == 'f') return false;
      }
    }

    _reportError(
      FormatException('Unable to parse bool from ${value.runtimeType}'),
      localOnError: onError,
      context: 'SafeJson.parseBool',
      rawValue: value,
    );
    return defaultValue;
  }

  /// Safely extracts a [Map<String, dynamic>] from [value].
  ///
  /// * If [value] is already `Map<String, dynamic>`, returns it as-is.
  /// * If [value] is a generic [Map], converts all keys to [String].
  /// * Returns [defaultValue] or an empty map `<String, dynamic>{}` if [value]
  ///   is invalid.
  static Map<String, dynamic> optMap(
    dynamic value, [
    Map<String, dynamic>? defaultValue,
  ]) => parseMap(value, defaultValue: defaultValue);

  /// Configurable variant of [optMap] supporting [onError] diagnostics.
  static Map<String, dynamic> parseMap(
    dynamic value, {
    Map<String, dynamic>? defaultValue,
    SafeJsonErrorCallback? onError,
  }) {
    if (value == null) return defaultValue ?? <String, dynamic>{};
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      final result = <String, dynamic>{};
      value.forEach((key, val) {
        final stringKey = key.toString();
        if (result.containsKey(stringKey)) {
          _reportError(
            StateError('Duplicate stringified key "$stringKey" in optMap'),
            localOnError: onError,
            context: 'SafeJson.parseMap',
            rawValue: value,
          );
        }
        result[stringKey] = val;
      });
      return result;
    }

    _reportError(
      FormatException('Expected Map, got ${value.runtimeType}'),
      localOnError: onError,
      context: 'SafeJson.parseMap',
      rawValue: value,
    );
    return defaultValue ?? <String, dynamic>{};
  }

  /// Safely extracts a [List] of mapped objects of type [T].
  ///
  /// Iterates through [value], extracts each [Map] element as
  /// `Map<String, dynamic>`, and applies [mapper].
  ///
  /// * When [strict] is `false` (default), non-[Map] items and items whose
  ///   [mapper] throws are reported to [onError] (or [SafeJson.onError]) and
  ///   skipped so valid entries are preserved.
  /// * When [strict] is `true`, non-[List] inputs (excluding `null`), non-[Map]
  ///   elements, or mapper errors throw immediately.
  static List<T> optList<T>(
    dynamic value,
    T Function(Map<String, dynamic> json) mapper, {
    List<T>? defaultValue,
    SafeJsonErrorCallback? onError,
    bool strict = false,
  }) {
    if (value == null) return defaultValue ?? <T>[];
    if (value is! List) {
      final error = FormatException('Expected List, got ${value.runtimeType}');
      _reportError(
        error,
        localOnError: onError,
        context: 'SafeJson.optList',
        rawValue: value,
      );
      if (strict) throw error;
      return defaultValue ?? <T>[];
    }

    final result = <T>[];
    for (var i = 0; i < value.length; i++) {
      final item = value[i];
      if (item is! Map) {
        final error = FormatException(
          'Expected Map at index $i, got ${item.runtimeType}',
        );
        _reportError(
          error,
          localOnError: onError,
          context: 'SafeJson.optList[$i]',
          rawValue: item,
        );
        if (strict) throw error;
        continue;
      }

      try {
        result.add(mapper(parseMap(item, onError: onError)));
      } catch (error, stackTrace) {
        _reportError(
          error,
          stackTrace: stackTrace,
          localOnError: onError,
          context: 'SafeJson.optList[$i]',
          rawValue: item,
        );
        if (strict) rethrow;
      }
    }
    return result;
  }

  static Type _typeOf<X>() => X;

  /// Safely extracts a [List] of primitive or direct types of type [T].
  ///
  /// Supports `String`, `int`, `double`, `num`, `bool` (and their nullable
  /// counterparts). Invalid elements are skipped gracefully by default.
  static List<T> optPrimitiveList<T>(dynamic value, [List<T>? defaultValue]) =>
      parsePrimitiveList<T>(value, defaultValue: defaultValue);

  /// Configurable variant of [optPrimitiveList] supporting strict mode,
  /// numeric/boolean parsing controls, and [onError] diagnostics.
  static List<T> parsePrimitiveList<T>(
    dynamic value, {
    List<T>? defaultValue,
    SafeIntMode intMode = SafeIntMode.truncate,
    bool allowNonFinite = false,
    bool allowSingleLetter = true,
    bool allowNonPrimitives = true,
    SafeJsonErrorCallback? onError,
    bool strict = false,
  }) {
    if (value == null) return defaultValue ?? <T>[];
    if (value is! List) {
      final error = FormatException('Expected List, got ${value.runtimeType}');
      _reportError(
        error,
        localOnError: onError,
        context: 'SafeJson.parsePrimitiveList',
        rawValue: value,
      );
      if (strict) throw error;
      return defaultValue ?? <T>[];
    }

    final activeCallback = onError ?? SafeJson.onError;
    final result = <T>[];
    final isNullable = null is T;
    final isString = T == String || T == _typeOf<String?>();
    final isInt = T == int || T == _typeOf<int?>();
    final isDouble = T == double || T == _typeOf<double?>();
    final isNum = T == num || T == _typeOf<num?>();
    final isBool = T == bool || T == _typeOf<bool?>();

    for (var i = 0; i < value.length; i++) {
      final item = value[i];
      if (item == null) {
        if (isNullable) {
          result.add(null as T);
        } else if (strict) {
          final error = FormatException('Unexpected null at index $i');
          _reportError(
            error,
            localOnError: onError,
            context: 'SafeJson.parsePrimitiveList[$i]',
            rawValue: item,
          );
          throw error;
        }
        continue;
      }

      if (item is T && !(item is double && !item.isFinite && !allowNonFinite)) {
        result.add(item);
        continue;
      }

      var innerReported = false;
      final SafeJsonErrorCallback? innerObserver = activeCallback == null
          ? null
          : (err) {
              innerReported = true;
              activeCallback(err);
            };

      dynamic coerced;
      if (isString) {
        coerced = parseString(
          item,
          allowNonPrimitives: allowNonPrimitives,
          onError: innerObserver,
        );
      } else if (isInt) {
        coerced = parseInt(item, mode: intMode, onError: innerObserver);
      } else if (isDouble) {
        coerced = parseDouble(
          item,
          allowNonFinite: allowNonFinite,
          onError: innerObserver,
        );
      } else if (isNum) {
        coerced = parseNum(
          item,
          allowNonFinite: allowNonFinite,
          onError: innerObserver,
        );
      } else if (isBool) {
        coerced = parseBool(
          item,
          allowSingleLetter: allowSingleLetter,
          onError: innerObserver,
        );
      }

      if (coerced != null && coerced is T) {
        result.add(coerced);
      } else {
        final error = FormatException(
          'Unable to coerce element at index $i (${item.runtimeType}) to $T',
        );
        if (!innerReported) {
          _reportError(
            error,
            localOnError: onError,
            context: 'SafeJson.parsePrimitiveList[$i]',
            rawValue: item,
          );
        }
        if (strict) throw error;
      }
    }
    return result;
  }

  /// Safely extracts a [String] from a hybrid/polyvalent field that could be
  /// either a raw [String] or a [Map] containing [mapKeyToExtract].
  ///
  /// When [value] is a [Map], checks [mapKeyToExtract] directly on [value] and
  /// inside known wrapper keys (without descending into unrelated nested objects).
  static String? optStringOrMapValue(
    dynamic value,
    String mapKeyToExtract, [
    String? defaultValue,
  ]) {
    if (value == null) return defaultValue;
    if (value is String) return value;
    if (value is Map) {
      final extracted = _findKeyInAnyMap(
        value,
        [mapKeyToExtract],
        maxDepth: 3,
        searchArbitraryMaps: false,
      );
      return parseString(
        extracted,
        defaultValue: defaultValue,
        allowNonPrimitives: false,
      );
    }
    return parseString(
      value,
      defaultValue: defaultValue,
      allowNonPrimitives: false,
    );
  }

  /// Safely extracts a [Map<String, dynamic>] from a hybrid/polyvalent field
  /// that could be either a [Map] or a raw [String] / finite primitive.
  static Map<String, dynamic> optMapOrFallbackString(
    dynamic value,
    String stringKeyAsFallback, [
    Map<String, dynamic>? defaultValue,
  ]) {
    if (value == null) return defaultValue ?? <String, dynamic>{};
    if (value is Map) return optMap(value);
    if (value is String) {
      return <String, dynamic>{stringKeyAsFallback: value};
    }
    if (value is num) {
      if (!value.isFinite) {
        _reportError(
          RangeError('Non-finite num rejected in optMapOrFallbackString'),
          context: 'SafeJson.optMapOrFallbackString',
          rawValue: value,
        );
        return defaultValue ?? <String, dynamic>{};
      }
      return <String, dynamic>{stringKeyAsFallback: value.toString()};
    }
    if (value is bool) {
      return <String, dynamic>{stringKeyAsFallback: value.toString()};
    }
    return defaultValue ?? <String, dynamic>{};
  }

  static dynamic _findKeyInAnyMap(
    Map<dynamic, dynamic> root,
    List<String> keys, {
    List<String>? wrappers,
    int maxDepth = 3,
    bool searchArbitraryMaps = false,
  }) {
    if (keys.isEmpty) return null;

    // 1. Direct root check for a non-null value in key priority order.
    for (final key in keys) {
      if (root.containsKey(key) && root[key] != null) {
        return root[key];
      }
    }

    if (maxDepth > 0) {
      final Set<String> wrapperSet = wrappers == null
          ? _defaultWrapperSet
          : Set<String>.of(wrappers);
      final List<String> wrapperOrder = wrappers ?? defaultWrappers;

      // Collect nested maps level-by-level (BFS) with cycle protection and
      // zero Map copying.
      final visited = Set<Map<dynamic, dynamic>>.identity()..add(root);
      final candidateMaps = <Map<dynamic, dynamic>>[];
      var frontier = <Map<dynamic, dynamic>>[root];

      for (var depth = 0; depth < maxDepth && frontier.isNotEmpty; depth++) {
        final nextFrontier = <Map<dynamic, dynamic>>[];
        for (final current in frontier) {
          for (final wrapperKey in wrapperOrder) {
            final nested = current[wrapperKey];
            if (nested is Map && visited.add(nested)) {
              candidateMaps.add(nested);
              nextFrontier.add(nested);
            }
          }

          if (searchArbitraryMaps) {
            for (final entry in current.entries) {
              final entryKey = entry.key;
              final entryValue = entry.value;
              if (entryValue is Map &&
                  !(entryKey is String && wrapperSet.contains(entryKey)) &&
                  visited.add(entryValue)) {
                candidateMaps.add(entryValue);
                nextFrontier.add(entryValue);
              }
            }
          }
        }
        frontier = nextFrontier;
      }

      // 2. Search collected maps strictly in caller's key priority order.
      for (final key in keys) {
        for (final map in candidateMaps) {
          if (map.containsKey(key) && map[key] != null) {
            return map[key];
          }
        }
      }
    }

    // 3. Fallback: return explicit null if any key is directly present at root.
    for (final key in keys) {
      if (root.containsKey(key)) {
        return root[key];
      }
    }

    return null;
  }
}

/// Extension on [Map<String, dynamic>] providing resilient key lookup and fluent getters.
extension SafeJsonExtension on Map<String, dynamic> {
  /// Searches for the first matching key from [keys].
  ///
  /// Key resolution order:
  /// 1. Direct key match in the current map with a non-null value.
  /// 2. Breadth-first search inside [wrappers] (defaults to
  ///    [SafeJson.defaultWrappers]) up to [maxDepth] levels, honoring [keys]
  ///    priority order.
  /// 3. When [searchArbitraryMaps] is `true`, also searches non-wrapper nested
  ///    maps at each BFS level. Disabled by default to prevent false-positive
  ///    collisions with nested child entities (e.g., `author.id`).
  /// 4. Direct key match in the current map even if its value is `null`.
  dynamic findKey(
    List<String> keys, {
    List<String>? wrappers,
    int maxDepth = 3,
    bool searchArbitraryMaps = false,
  }) => SafeJson._findKeyInAnyMap(
    this,
    keys,
    wrappers: wrappers,
    maxDepth: maxDepth,
    searchArbitraryMaps: searchArbitraryMaps,
  );

  dynamic _findValue(dynamic key) {
    if (key is String) {
      return findKey([key]);
    }
    if (key is Iterable<String>) {
      final keys = key is List<String> ? key : key.toList(growable: false);
      return findKey(keys);
    }
    if (key is Iterable) {
      final keys = <String>[];
      for (final item in key) {
        if (item is String) {
          keys.add(item);
        } else if (item != null) {
          SafeJson._reportError(
            ArgumentError.value(item, 'key', 'Expected String key in Iterable'),
            context: 'SafeJsonExtension._findValue',
            rawValue: item,
          );
        }
      }
      if (keys.isEmpty) return null;
      return findKey(keys);
    }
    if (key != null) {
      SafeJson._reportError(
        ArgumentError.value(key, 'key', 'Expected String or Iterable<String>'),
        context: 'SafeJsonExtension._findValue',
        rawValue: key,
      );
    }
    return null;
  }

  /// Safely extracts a [String] value for [key] (`String` or `Iterable<String>`).
  String? getSafeString(dynamic key, [String? defaultValue]) {
    final value = _findValue(key);
    return SafeJson.optString(value, defaultValue);
  }

  /// Safely extracts an [int] value for [key] (`String` or `Iterable<String>`).
  int? getSafeInt(dynamic key, [int? defaultValue]) {
    final value = _findValue(key);
    return SafeJson.optInt(value, defaultValue);
  }

  /// Safely extracts a finite [double] value for [key] (`String` or `Iterable<String>`).
  double? getSafeDouble(dynamic key, [double? defaultValue]) {
    final value = _findValue(key);
    return SafeJson.optDouble(value, defaultValue);
  }

  /// Safely extracts a finite [num] value for [key] (`String` or `Iterable<String>`).
  num? getSafeNum(dynamic key, [num? defaultValue]) {
    final value = _findValue(key);
    return SafeJson.optNum(value, defaultValue);
  }

  /// Safely extracts a [bool] value for [key] (`String` or `Iterable<String>`).
  bool? getSafeBool(dynamic key, [bool? defaultValue]) {
    final value = _findValue(key);
    return SafeJson.optBool(value, defaultValue);
  }

  /// Safely extracts a nested [Map<String, dynamic>] for [key].
  Map<String, dynamic> getSafeMap(
    dynamic key, [
    Map<String, dynamic>? defaultValue,
  ]) {
    final value = _findValue(key);
    return SafeJson.optMap(value, defaultValue);
  }

  /// Safely extracts a [List] of mapped objects for [key].
  List<T> getSafeList<T>(
    dynamic key,
    T Function(Map<String, dynamic> json) mapper, {
    List<T>? defaultValue,
    SafeJsonErrorCallback? onError,
    bool strict = false,
  }) {
    final value = _findValue(key);
    return SafeJson.optList<T>(
      value,
      mapper,
      defaultValue: defaultValue,
      onError: onError,
      strict: strict,
    );
  }

  /// Safely extracts a [List] of primitive types for [key].
  List<T> getSafePrimitiveList<T>(dynamic key, [List<T>? defaultValue]) {
    final value = _findValue(key);
    return SafeJson.optPrimitiveList<T>(value, defaultValue);
  }

  /// Safely extracts a [String] from a hybrid field (`String` or `Map` with
  /// [mapKeyToExtract]) at [key].
  String? getSafeStringOrMapValue(
    dynamic key,
    String mapKeyToExtract, [
    String? defaultValue,
  ]) {
    final value = _findValue(key);
    return SafeJson.optStringOrMapValue(value, mapKeyToExtract, defaultValue);
  }

  /// Safely extracts a [Map<String, dynamic>] from a hybrid field (`Map` or
  /// primitive wrapped under [stringKeyAsFallback]) at [key].
  Map<String, dynamic> getSafeMapOrFallbackString(
    dynamic key,
    String stringKeyAsFallback, [
    Map<String, dynamic>? defaultValue,
  ]) {
    final value = _findValue(key);
    return SafeJson.optMapOrFallbackString(
      value,
      stringKeyAsFallback,
      defaultValue,
    );
  }
}
