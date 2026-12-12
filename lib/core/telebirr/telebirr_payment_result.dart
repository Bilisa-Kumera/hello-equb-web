import 'dart:convert';

/// Outcome reported by the Telebirr SuperApp after the native pay sheet closes.
enum TelebirrPaymentOutcome {
  /// Telebirr explicitly reported success.
  success,

  /// Telebirr explicitly reported a failure (non-success code / status).
  failed,

  /// The user cancelled the payment.
  cancelled,

  /// The callback fired with no payload, or one that says neither success nor
  /// failure. It is not reported as a failure: the user is taken to their
  /// equbs, where the backend shows what was actually paid.
  unknown,
}

class TelebirrPaymentResult {
  const TelebirrPaymentResult({
    required this.outcome,
    this.code,
    this.message,
    this.raw,
  });

  final TelebirrPaymentOutcome outcome;
  final String? code;
  final String? message;
  final Object? raw;

  /// True when the app should move the user on to their equbs.
  bool get shouldNavigate =>
      outcome == TelebirrPaymentOutcome.success ||
      outcome == TelebirrPaymentOutcome.unknown;

  /// The reply as Telebirr sent it, for showing to the user. Null if empty.
  String? get details {
    final value = raw;
    if (value == null) return message;
    String text;
    try {
      text = value is String ? value : jsonEncode(value);
    } catch (_) {
      text = value.toString();
    }
    text = text.trim();
    if (text.isEmpty) return message;
    return text.length > 200 ? '${text.substring(0, 200)}…' : text;
  }

  /// Text to show when the payment failed.
  String get errorText {
    final reason = message ?? details ?? 'no reason given by Telebirr';
    final suffix = code != null && code != reason ? ' (code $code)' : '';
    return 'Payment failed: $reason$suffix';
  }

  static final _failureWords =
      RegExp('fail|error|insufficient|reject|denied|declined|expired|timeout');

  static const _codeKeys = <String>[
    'code',
    'resultCode',
    'result_code',
    'errCode',
    'errorCode',
    'status',
    'tradeStatus',
    'trade_status',
    'result',
  ];

  static const _messageKeys = <String>[
    'message',
    'msg',
    'errMsg',
    'errorMsg',
    'resultMsg',
    'desc',
  ];

  static const _successValues = <String>{
    '0',
    '0000',
    '200',
    'success',
    'succeeded',
    'successful',
    'completed',
    'complete',
    'paid',
    'pay_success',
    'trade_success',
    'ok',
    'true',
  };

  /// Builds a result from the raw arguments the native bridge passed to the
  /// callback. Arguments must already be converted to Dart values
  /// (String / num / bool / Map / List).
  factory TelebirrPaymentResult.fromCallbackArgs(List<Object?> args) {
    final first = args.firstWhere(
      (a) => a != null && !(a is String && a.trim().isEmpty),
      orElse: () => null,
    );
    return TelebirrPaymentResult.fromValue(first);
  }

  factory TelebirrPaymentResult.fromValue(Object? value) {
    if (value == null) {
      return const TelebirrPaymentResult(outcome: TelebirrPaymentOutcome.unknown);
    }

    Object? parsed = value;
    if (value is String) {
      final text = value.trim();
      if (text.startsWith('{') || text.startsWith('[')) {
        try {
          parsed = jsonDecode(text);
        } catch (_) {
          parsed = text;
        }
      } else {
        return _fromPlainText(text, raw: value);
      }
    }

    if (parsed is bool) {
      // A bare `false` carries no error information.
      return TelebirrPaymentResult(
        outcome: parsed
            ? TelebirrPaymentOutcome.success
            : TelebirrPaymentOutcome.unknown,
        raw: value,
      );
    }

    if (parsed is num) {
      return _fromCode(parsed.toString(), null, raw: value);
    }

    if (parsed is List) {
      return TelebirrPaymentResult.fromCallbackArgs(parsed.cast<Object?>());
    }

    if (parsed is Map) {
      return _fromMap(parsed, raw: value);
    }

    return _fromPlainText(parsed.toString(), raw: value);
  }

  static TelebirrPaymentResult _fromMap(Map<dynamic, dynamic> map,
      {required Object? raw}) {
    String? code;
    for (final key in _codeKeys) {
      final v = map[key];
      if (v == null || v is Map || v is List) continue;
      final s = v.toString().trim();
      if (s.isEmpty) continue;
      code = s;
      break;
    }

    String? message;
    for (final key in _messageKeys) {
      final v = map[key];
      if (v == null) continue;
      final s = v.toString().trim();
      if (s.isEmpty) continue;
      message = s;
      break;
    }

    if (code != null) return _fromCode(code, message, raw: raw);

    // Some bridges wrap the payload: { data: {...} } / { result: {...} }.
    for (final key in const ['data', 'result', 'response', 'payload']) {
      final nested = map[key];
      if (nested is Map || nested is String) {
        final inner = TelebirrPaymentResult.fromValue(nested);
        if (inner.outcome != TelebirrPaymentOutcome.unknown) {
          return TelebirrPaymentResult(
            outcome: inner.outcome,
            code: inner.code,
            message: inner.message ?? message,
            raw: raw,
          );
        }
      }
    }

    if (message != null) {
      final fromText = _fromPlainText(message, raw: raw);
      if (fromText.outcome != TelebirrPaymentOutcome.unknown) return fromText;
    }

    return TelebirrPaymentResult(
      outcome: TelebirrPaymentOutcome.unknown,
      message: message,
      raw: raw,
    );
  }

  static TelebirrPaymentResult _fromCode(String code, String? message,
      {required Object? raw}) {
    final normalized = code.trim().toLowerCase();
    final text = '$normalized ${message?.toLowerCase() ?? ''}';
    final TelebirrPaymentOutcome outcome;
    if (_successValues.contains(normalized)) {
      outcome = TelebirrPaymentOutcome.success;
    } else if (normalized == '-3' || text.contains('cancel')) {
      outcome = TelebirrPaymentOutcome.cancelled;
    } else if ((num.tryParse(normalized) ?? 0) < 0 ||
        _failureWords.hasMatch(text)) {
      outcome = TelebirrPaymentOutcome.failed;
    } else if (text.contains('success')) {
      outcome = TelebirrPaymentOutcome.success;
    } else {
      // An unrecognised code is not proof of failure.
      outcome = TelebirrPaymentOutcome.unknown;
    }
    return TelebirrPaymentResult(
      outcome: outcome,
      code: code,
      message: message,
      raw: raw,
    );
  }

  static TelebirrPaymentResult _fromPlainText(String text,
      {required Object? raw}) {
    final t = text.toLowerCase();
    TelebirrPaymentOutcome outcome = TelebirrPaymentOutcome.unknown;
    if (t.contains('cancel')) {
      outcome = TelebirrPaymentOutcome.cancelled;
    } else if (_failureWords.hasMatch(t)) {
      outcome = TelebirrPaymentOutcome.failed;
    } else if (_successValues.contains(t) || t.contains('success')) {
      outcome = TelebirrPaymentOutcome.success;
    }
    return TelebirrPaymentResult(outcome: outcome, message: text, raw: raw);
  }

  @override
  String toString() =>
      'TelebirrPaymentResult(outcome: ${outcome.name}, code: $code, message: $message, raw: $raw)';
}
