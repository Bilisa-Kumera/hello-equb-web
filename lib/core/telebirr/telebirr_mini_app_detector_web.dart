// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:async';
import 'dart:convert';
import 'dart:js' as js;
import 'dart:js_util' as js_util;

import 'package:helloequb/core/logging/app_logger.dart';

import 'telebirr_mini_app_detector.dart';
import 'telebirr_payment_result.dart';

class _TelebirrMiniAppDetectorWeb implements TelebirrMiniAppDetector {
  dynamic _cachedXm;
  dynamic _cachedConsumerApp;

  @override
  bool isTelebirrMiniApp() {
    final win = js_util.globalThis;
    _cachedConsumerApp = _safeGet(win, 'consumerapp');
    if (_cachedConsumerApp != null) return true;

    try {
      if (js.context.hasProperty('consumerapp') && js.context['consumerapp'] != null) {
        _cachedConsumerApp = js.context['consumerapp'];
        return true;
      }
    } catch (_) {}

    final navigator = _safeGet(win, 'navigator');
    final ua = _safeGet(navigator, 'userAgent')?.toString().toLowerCase();
    return ua != null &&
        (ua.contains('telebirr') ||
            ua.contains('consumerapp') ||
            ua.contains('xm/'));
  }

  @override
  Map<String, dynamic> getBridgeSnapshot() {
    final win = js_util.globalThis;
    final consumerapp = _safeGet(win, 'consumerapp');
    final xm = _safeGet(win, 'xm');
    final nativeFn = _safeGet(xm, 'native');
    final navigator = _safeGet(win, 'navigator');
    return <String, dynamic>{
      'has.consumerapp': consumerapp != null,
      'has.xm': xm != null,
      'has.xm.native':
          nativeFn != null && js_util.typeofEquals(nativeFn, 'function'),
      'userAgent': _safeGet(navigator, 'userAgent')?.toString(),
      'isTelebirrMiniApp': isTelebirrMiniApp(),
      'detectedAt': DateTime.now().toIso8601String(),
    };
  }

  @override
  Future<String?> getMiniAppToken({String? appId}) async {
    final win = js_util.globalThis;
    for (final target in <dynamic>[
      _cachedConsumerApp ?? _safeGet(win, 'consumerapp'),
      win,
    ]) {
      final token = await _callTokenMethod(target, appId);
      if (token != null && token.isNotEmpty) return token;
    }

    try {
      final xm = _cachedXm ?? _safeGet(win, 'xm');
      final nativeFn = _safeGet(xm, 'native');
      if (nativeFn != null && js_util.typeofEquals(nativeFn, 'function')) {
        final result = js_util.callMethod(xm, 'native', [
          'getMiniAppToken',
          js_util.jsify({'appId': appId ?? ''}),
        ]);
        final resolved = await _unwrapMaybePromise(result);
        return _readToken(resolved);
      }
    } catch (e) {
      AppLogger.warn('[TelebirrDetector] xm.native token error: $e');
    }

    return null;
  }

  /// Monotonic id of the most recent payment request. Callbacks from an older
  /// request (or a second callback for the same request) are ignored.
  static int _paymentSeq = 0;

  @override
  Future<Map<String, dynamic>> startTelebirrPayment(
    dynamic rawRequest, {
    void Function(TelebirrPaymentResult result)? onResult,
  }) async {
    final rawRequestText = rawRequest?.toString().trim() ?? '';
    if (rawRequestText.isEmpty) {
      return const {'success': false, 'error': 'NO_RAW_REQUEST'};
    }

    final win = js_util.globalThis;
    final int seq = ++_paymentSeq;
    var delivered = false;

    void deliver(TelebirrPaymentResult result) {
      if (delivered || seq != _paymentSeq) {
        AppLogger.warn(
            '[TelebirrDetector] ignoring stale/duplicate pay callback: $result');
        return;
      }
      delivered = true;
      AppLogger.log('[TelebirrDetector] payment result: $result');
      if (onResult == null) return;
      // Run outside the JS callback stack so a Dart exception can't break the
      // native bridge, and so Flutter processes it on its own event loop.
      scheduleMicrotask(() {
        try {
          onResult(result);
        } catch (e, st) {
          AppLogger.error('[TelebirrDetector] onResult failed: $e\n$st');
        }
      });
    }

    // Telebirr calls `functionCallBackName` once the user taps OK / closes the
    // native result screen. Accept any number of args of any JS type.
    void onNativeCallback([Object? a, Object? b, Object? c]) {
      final args = <Object?>[a, b, c].map(_toDart).toList();
      AppLogger.success('[TelebirrDetector] handleinitDataCallback args=$args');
      deliver(TelebirrPaymentResult.fromCallbackArgs(args));
    }

    js_util.setProperty(
      win,
      _payCallbackName,
      js.allowInterop(onNativeCallback),
    );

    // 1) Official SuperApp H5 bridge: consumerapp.evaluate(js_fun_start_pay).
    //    evaluate() normally returns undefined — that is NOT a failure. The
    //    result arrives later via the callback above.
    final consumerapp = _cachedConsumerApp ?? _safeGet(win, 'consumerapp');
    final evaluate = _safeGet(consumerapp, 'evaluate');
    if (consumerapp != null &&
        evaluate != null &&
        js_util.typeofEquals(evaluate, 'function')) {
      final payload = <String, Object>{
        'functionName': 'js_fun_start_pay',
        'params': {
          'rawRequest': rawRequestText,
          'functionCallBackName': _payCallbackName,
        },
      };
      Object? lastError;
      for (final arg in <Object Function()>[
        () => jsonEncode(payload),
        () => js_util.jsify(payload) as Object,
      ]) {
        try {
          js_util.callMethod(consumerapp, 'evaluate', [arg()]);
          AppLogger.log('[TelebirrDetector] js_fun_start_pay sent (seq=$seq)');
          return {'success': true, 'bridge': 'consumerapp'};
        } catch (e) {
          lastError = e;
          AppLogger.warn('[TelebirrDetector] consumerapp.evaluate threw: $e');
        }
      }
      return {
        'success': false,
        'error': 'BRIDGE_ERROR',
        'message': lastError?.toString() ?? 'consumerapp.evaluate failed',
      };
    }

    // 2) Host-injected xm.native (only when consumerapp is absent). The
    //    superapp.js shim of xm.native needs consumerapp, so it would just
    //    reject here — that is reported as a failed result.
    final xm = _cachedXm ?? _safeGet(win, 'xm');
    final nativeFn = _safeGet(xm, 'native');
    if (nativeFn != null && js_util.typeofEquals(nativeFn, 'function')) {
      try {
        final ret = js_util.callMethod(xm, 'native', [
          'startTelebirrPayment',
          js_util.jsify({
            'rawRequest': rawRequestText,
            'functionCallBackName': _payCallbackName,
          }),
        ]);
        _unwrapMaybePromise(ret).then((value) {
          if (value != null) {
            deliver(TelebirrPaymentResult.fromValue(_toDart(value)));
          }
        }).catchError((Object e) {
          deliver(TelebirrPaymentResult(
            outcome: TelebirrPaymentOutcome.failed,
            message: e.toString(),
          ));
        });
        return {'success': true, 'bridge': 'xm.native'};
      } catch (e) {
        AppLogger.warn('[TelebirrDetector] xm.native threw: $e');
      }
    }

    // 3) Page-level helper, if one was injected.
    if (js_util.hasProperty(win, 'startTelebirrPayment')) {
      try {
        js_util.callMethod(win, 'startTelebirrPayment', [rawRequestText]);
        return {'success': true, 'bridge': 'window.startTelebirrPayment'};
      } catch (e) {
        AppLogger.warn('[TelebirrDetector] window.startTelebirrPayment threw: $e');
      }
    }

    return const {
      'success': false,
      'error': 'NO_TELEBIRR_BRIDGE',
      'message': 'Not running inside Telebirr Mini App or bridge not ready.',
    };
  }

  static const _payCallbackName = 'handleinitDataCallback';

  /// Converts a raw JS value to Dart (String/num/bool/Map/List/null).
  Object? _toDart(Object? value) {
    if (value == null) return null;
    if (value is String || value is num || value is bool) return value;
    try {
      return js_util.dartify(value);
    } catch (_) {}
    try {
      final json = js_util.getProperty<Object?>(js_util.globalThis, 'JSON');
      final s = js_util.callMethod<Object?>(json!, 'stringify', [value]);
      if (s is String) return s;
    } catch (_) {}
    return value.toString();
  }

  @override
  dynamic get consumerappBridge =>
      _cachedConsumerApp ??= _safeGet(js_util.globalThis, 'consumerapp');

  @override
  dynamic get xmBridge => _cachedXm ??= _safeGet(js_util.globalThis, 'xm');

  dynamic _safeGet(dynamic target, String prop) {
    try {
      if (target == null || !js_util.hasProperty(target, prop)) return null;
      return js_util.getProperty(target, prop);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _callTokenMethod(dynamic target, String? appId) async {
    if (target == null) return null;
    for (final method in const <String>['getMiniAppToken', 'getToken']) {
      try {
        if (!js_util.hasProperty(target, method)) continue;
        final args = appId == null ? const [] : [appId];
        final result = js_util.callMethod(target, method, args);
        final token = _readToken(await _unwrapMaybePromise(result));
        if (token != null && token.isNotEmpty) return token;
      } catch (e) {
        AppLogger.warn('[TelebirrDetector] $method failed: $e');
      }
    }
    return null;
  }

  Future<dynamic> _unwrapMaybePromise(dynamic value) async {
    if (value == null) return null;
    try {
      if (js_util.hasProperty(value, 'then')) {
        return await js_util.promiseToFuture<dynamic>(value);
      }
    } catch (_) {}
    return value;
  }

  String? _readToken(dynamic value) {
    if (value == null) return null;
    if (value is String) return value.trim().isEmpty ? null : value;
    try {
      for (final key in const ['token', 'accessToken', 'authToken']) {
        if (!js_util.hasProperty(value, key)) continue;
        final token = _readToken(js_util.getProperty(value, key));
        if (token != null) return token;
      }
      if (js_util.hasProperty(value, 'data')) {
        return _readToken(js_util.getProperty(value, 'data'));
      }
    } catch (_) {}
    return null;
  }
}

TelebirrMiniAppDetector createTelebirrMiniAppDetectorImpl() =>
    _TelebirrMiniAppDetectorWeb();
