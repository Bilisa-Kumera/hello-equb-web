import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:helloequb/core/logging/app_logger.dart';
import 'package:helloequb/core/routing/app_router.dart';
import 'package:helloequb/core/telebirr/telebirr_payment_result.dart';
import 'package:helloequb/provider/getmyequb_provider.dart';
import 'package:helloequb/provider/joined_equbs_status_provider.dart';
import 'package:helloequb/utils/main_nav_helper.dart';
import 'package:provider/provider.dart';

DateTime? _lastPostPaymentNav;

/// Reacts to the reply from the Telebirr SuperApp pay sheet: moves on to
/// "My Equbs" unless Telebirr reported a failure or cancellation, in which case
/// the user stays put and sees the reason.
Future<void> handleTelebirrPaymentResult(
  TelebirrPaymentResult result, {
  BuildContext? context,
}) async {
  if (!result.shouldNavigate) {
    _showMessage(
      context,
      result.outcome == TelebirrPaymentOutcome.cancelled
          ? 'Payment cancelled'
          : result.errorText,
    );
    return;
  }

  await goToMyEqubsAfterPayment(fallbackContext: context);
}

void _showMessage(BuildContext? context, String message) {
  final target = context != null && context.mounted
      ? context
      : AppRouter.navigatorKey?.currentContext;
  if (target == null || !target.mounted) return;
  ScaffoldMessenger.maybeOf(target)?.showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
  );
}

/// Takes the user to "My Equbs" after a successful join or round payment and
/// makes sure the list shows fresh data.
///
/// Safe to call from anywhere — native bridge callbacks, socket listeners or
/// screens that may already be disposed — because it uses the app router
/// rather than the caller's [BuildContext]. Repeated calls within a few
/// seconds (e.g. the Telebirr callback and the `payment-success` socket event
/// both firing) are collapsed into one.
Future<void> goToMyEqubsAfterPayment({BuildContext? fallbackContext}) async {
  final now = DateTime.now();
  final last = _lastPostPaymentNav;
  if (last != null && now.difference(last) < const Duration(seconds: 4)) {
    AppLogger.log('[PostPaymentNav] duplicate trigger ignored');
    return;
  }
  _lastPostPaymentNav = now;

  final router = AppRouter.instance;
  final navKey = AppRouter.navigatorKey;

  if (!kIsWeb || router == null || navKey == null) {
    // Mobile (no GoRouter): reuse the existing shell navigation.
    final ctx = fallbackContext ?? navKey?.currentContext;
    if (ctx != null && ctx.mounted) {
      await navigateToMainShell(ctx, initialIndex: 0);
    }
    return;
  }

  final String currentPath =
      router.routerDelegate.currentConfiguration.uri.path;
  final bool shellAlreadyMounted = currentPath == '/my-equbs';

  // Close anything pushed imperatively on top of the current page: payment
  // arrangement / payment method screens, the equb detail, loaders, dialogs.
  try {
    navKey.currentState?.popUntil((route) => route.isFirst);
  } catch (e) {
    AppLogger.warn('[PostPaymentNav] popUntil failed: $e');
  }

  AppLogger.log(
      '[PostPaymentNav] going to /my-equbs (from $currentPath, reuse=$shellAlreadyMounted)');
  router.go('/my-equbs');

  // A fresh /my-equbs page fetches on mount. If we stayed on the same page
  // (round payment started from My Equbs), refresh it explicitly.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final ctx = navKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    try {
      ctx.read<JoinedEqubsStatusProvider>().refresh(silent: true);
      if (shellAlreadyMounted) {
        ctx.read<GetMyEqubProvider>().reload();
      }
    } catch (e) {
      AppLogger.warn('[PostPaymentNav] refresh failed: $e');
    }
  });
}
