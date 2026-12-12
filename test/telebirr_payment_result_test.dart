import 'package:flutter_test/flutter_test.dart';
import 'package:helloequb/core/telebirr/telebirr_payment_result.dart';

TelebirrPaymentOutcome o(List<Object?> args) =>
    TelebirrPaymentResult.fromCallbackArgs(args).outcome;

void main() {
  test('no payload is unknown and still navigates', () {
    expect(o([]), TelebirrPaymentOutcome.unknown);
    expect(o([null, '']), TelebirrPaymentOutcome.unknown);
    expect(TelebirrPaymentResult.fromCallbackArgs([]).shouldNavigate, isTrue);
  });

  test('success codes', () {
    expect(o([{'code': 0}]), TelebirrPaymentOutcome.success);
    expect(o(['{"resultCode":"0"}']), TelebirrPaymentOutcome.success);
    expect(o([{'trade_status': 'Completed'}]), TelebirrPaymentOutcome.success);
    expect(o([{'data': {'code': '0000'}}]), TelebirrPaymentOutcome.success);
    expect(o(['success']), TelebirrPaymentOutcome.success);
  });

  test('failure and cancel do not navigate', () {
    final f = TelebirrPaymentResult.fromCallbackArgs([
      {'code': -1, 'msg': 'Insufficient balance'}
    ]);
    expect(f.outcome, TelebirrPaymentOutcome.failed);
    expect(f.message, 'Insufficient balance');
    expect(f.shouldNavigate, isFalse);
    expect(o([{'code': 'USER_CANCEL'}]), TelebirrPaymentOutcome.cancelled);
    expect(o(['{"code":"2","message":"User cancelled"}']),
        TelebirrPaymentOutcome.cancelled);
    expect(o(['payment failed']), TelebirrPaymentOutcome.failed);
  });

  test('unrecognised replies are not reported as failures', () {
    expect(o([{'code': 1}]), TelebirrPaymentOutcome.unknown);
    expect(o([{'status': 'PENDING'}]), TelebirrPaymentOutcome.unknown);
    expect(o([false]), TelebirrPaymentOutcome.unknown);
    expect(o([-3]), TelebirrPaymentOutcome.cancelled);
    expect(o([-1]), TelebirrPaymentOutcome.failed);
    expect(o([{'code': 5, 'msg': 'Insufficient balance'}]),
        TelebirrPaymentOutcome.failed);
  });

  test('failure text carries the Telebirr reason', () {
    expect(
        TelebirrPaymentResult.fromCallbackArgs([
          {'code': -1, 'msg': 'Insufficient balance'}
        ]).errorText,
        'Payment failed: Insufficient balance (code -1)');
    expect(TelebirrPaymentResult.fromCallbackArgs([{'code': -2}]).errorText,
        'Payment failed: {"code":-2} (code -2)');
  });
}
