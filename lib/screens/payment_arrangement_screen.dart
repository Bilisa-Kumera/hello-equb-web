// ignore_for_file: must_be_immutable, deprecated_member_use

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:helloequb/utils/colors_constant.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:helloequb/core/api_url.dart';
import 'package:helloequb/core/logging/app_logger.dart';
import 'package:helloequb/core/telebirr/telebirr_mini_app_detector.dart';
import 'package:helloequb/screens/join_ekub_detail.dart';
import 'package:helloequb/screens/my_ekub_detail_screen.dart';
import 'package:helloequb/screens/payment_screen.dart';
import 'package:helloequb/utils/app_localizations.dart';
import 'package:helloequb/utils/getx_storage_custom.dart';
import 'package:helloequb/utils/lang_constants.dart';
import 'package:helloequb/utils/main_nav_helper.dart';
import 'package:helloequb/utils/secure_storage.dart';
import 'package:helloequb/utils/style_constants.dart';
import 'package:helloequb/core/telebirr/telebirr_mini_app_detector.dart';

class PaymentArragement extends StatefulWidget {
  final String? ekubId;
  final String? ekubAmount;
  final String? ekubName;
  final String? ekubRound;
  final List<String>? lotteries;
  final List<int>? paidForEachLotteries;
  List<ListItem>? selectedJoinOption;
  List<ListItems>? selectedJoinOptions;

  final String? selectedAmount;
  String? joinOption, joinAmount;
  final double? expectedAmount;
  final String? round, type;

  PaymentArragement(
      {super.key,
      this.paidForEachLotteries,
      this.lotteries,
      this.ekubName,
      this.ekubId,
      this.ekubAmount,
      this.ekubRound,
      this.selectedAmount,
      this.selectedJoinOption,
      this.selectedJoinOptions,
      this.joinAmount,
      this.joinOption,
      this.expectedAmount,
      this.round,
      this.type});

  @override
  State<PaymentArragement> createState() => _PaymentArragementState();
}

class _PaymentArragementState extends State<PaymentArragement> {
  double totalTobePaid = 0;
  List<TextEditingController> controllers = [];
  List<double> stepAmounts = [];
  List<bool> hasError = [];
  bool _isContinuing = false;
  bool _showZeroTotalError = false;
  bool _isFromTelebirrMiniApp = false;
  final DataController _dataController = DataController();

  bool _detectIsTelebirrSuperApp() {
    if (!kIsWeb) return false;
    if (_dataController.retrieveData<bool>('isFromTelebirrMiniApp') == true) {
      return true;
    }
    try {
      final detector = createTelebirrMiniAppDetector();
      if (detector.isTelebirrMiniApp()) {
        _dataController.storeData('isFromTelebirrMiniApp', true);
        _dataController.storeData('isCbeBirr', false);
        return true;
      }
    } catch (e) {
      AppLogger.warn('Error checking Telebirr mini-app detector: $e');
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _isFromTelebirrMiniApp = _detectIsTelebirrSuperApp();

    if (widget.selectedJoinOption == null && widget.lotteries != null) {
      widget.selectedJoinOption =
          List.generate(widget.lotteries!.length, (index) {
        return ListItem(
          title: widget.lotteries![index],
          subtitle: widget.lotteries![index],
        );
      });
    }

    final options = widget.selectedJoinOption ?? [];
    stepAmounts = options
        .asMap()
        .entries
        .map((entry) => _stepAmountForItem(entry.key, entry.value))
        .toList();
    controllers = options.asMap().entries.map((entry) {
      final item = entry.value;
      final initialAmount = _initialAmountForItem(entry.key, item);
      final controller =
          TextEditingController(text: _formatAmount(initialAmount));
      controller.addListener(_updateTotal);
      _syncItemAmount(entry.key, initialAmount);
      return controller;
    }).toList();

    hasError = List.generate(options.length, (_) => false);

    totalTobePaid = _calculateTotal();

    final detector = createTelebirrMiniAppDetector();
    if (detector.isTelebirrMiniApp()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        validateAndContinue();
      });
    }
  }

  double _parseAmount(String value) =>
      double.tryParse(value.replaceAll(',', '')) ?? 0;

  double _stepAmountForItem(int index, ListItem item) {
    if (widget.type == 'payment' &&
        widget.selectedJoinOptions != null &&
        index < widget.selectedJoinOptions!.length) {
      final roundAmount = widget.selectedJoinOptions![index].roundAmount;
      if (roundAmount > 0) return roundAmount;
    }

    final fromSubtitle = _parseAmount(item.subtitle);
    if (fromSubtitle > 0) return fromSubtitle;

    return _parseAmount(widget.ekubAmount ?? '');
  }

  double _initialAmountForItem(int index, ListItem item) {
    if (_isFullyPaid(index)) return 0;

    final fromSubtitle = _parseAmount(item.subtitle);
    if (fromSubtitle > 0) return fromSubtitle;

    return _parseAmount(widget.ekubAmount ?? '');
  }

  bool _isFullyPaid(int index) {
    return widget.type == 'payment' &&
        widget.selectedJoinOptions != null &&
        index < widget.selectedJoinOptions!.length &&
        widget.selectedJoinOptions![index].isFullyPaid;
  }

  double _maxPayableForItem(int index) {
    if (widget.type == 'payment' &&
        widget.selectedJoinOptions != null &&
        index < widget.selectedJoinOptions!.length) {
      return widget.selectedJoinOptions![index].maxPayableAmount;
    }
    return double.infinity;
  }

  bool _canIncrement(int index) {
    if (_isFullyPaid(index)) return false;
    final step = stepAmounts[index];
    if (step <= 0) return false;
    final current = _parseAmount(controllers[index].text);
    final maxPayable = _maxPayableForItem(index);
    return current < maxPayable - 0.01;
  }

  String _formatAmount(double amount) {
    if (amount == amount.roundToDouble()) {
      return amount.toInt().toString();
    }
    return amount.toString();
  }

  void _syncItemAmount(int index, double amount) {
    final text = _formatAmount(amount);
    widget.selectedJoinOption![index].subtitle = text;
    if (widget.type == 'payment' &&
        widget.selectedJoinOptions != null &&
        index < widget.selectedJoinOptions!.length) {
      widget.selectedJoinOptions![index].subtitle = text;
    }
  }

  void _setAmount(int index, double amount) {
    controllers[index].text = _formatAmount(amount);
    hasError[index] = false;
    _showZeroTotalError = false;
    _syncItemAmount(index, amount);
    setState(() {
      totalTobePaid = _calculateTotal();
    });
  }

  void _incrementAmount(int index) {
    if (_isFullyPaid(index)) return;
    final step = stepAmounts[index];
    if (step <= 0) return;
    final current = _parseAmount(controllers[index].text);
    final maxPayable = _maxPayableForItem(index);
    if (current >= maxPayable - 0.01) return;
    final next = (current + step).clamp(0.0, maxPayable);
    if (next <= current) return;
    _setAmount(index, next);
  }

  void _decrementAmount(int index) {
    if (_isFullyPaid(index)) return;
    final step = stepAmounts[index];
    if (step <= 0) return;
    final current = _parseAmount(controllers[index].text);
    final next = current - step;
    if (next < 0) return;
    _setAmount(index, next);
  }

  double _calculateTotal() {
    double total = 0;
    for (var controller in controllers) {
      final text = controller.text.trim();
      if (text.isNotEmpty) {
        total += double.tryParse(text.replaceAll(',', '')) ?? 0;
      }
    }
    return total;
  }

  void _updateTotal() {
    final nextTotal = _calculateTotal();
    if (nextTotal == totalTobePaid) return;
    setState(() => totalTobePaid = nextTotal);
  }

  @override
  void dispose() {
    for (var controller in controllers) {
      controller.removeListener(_updateTotal);
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> validateAndContinue() async {
    if (_isContinuing) return;

    bool hasValidationError = false;
    for (int i = 0; i < controllers.length; i++) {
      if (_isFullyPaid(i)) {
        hasError[i] = false;
        continue;
      }
      final text = controllers[i].text.trim();
      if (text.isEmpty) {
        hasError[i] = true;
        hasValidationError = true;
      } else {
        hasError[i] = false;
      }
    }

    final total = _calculateTotal();
    if (total <= 0) {
      hasValidationError = true;
      _showZeroTotalError = true;
    } else {
      _showZeroTotalError = false;
    }

    // Removing the blocking check for hasExceededError based on user request.

    if (hasValidationError) {
      setState(() {});
      return;
    }

    setState(() => _isContinuing = true);

    if (!mounted) return;

    final bool isTelebirr = _isFromTelebirrMiniApp || _detectIsTelebirrSuperApp();
    AppLogger.log(
      'PaymentArrangement validateAndContinue | isTelebirr=$isTelebirr | isWeb=$kIsWeb',
    );

    // When inside the Telebirr Super App, skip the payment method selection
    // screen and directly trigger the Telebirr mini-app payment bridge.
    if (isTelebirr) {
      await _directTelebirrMiniAppPayment(total);
      if (mounted) setState(() => _isContinuing = false);
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PaymentScreen(
          ekubName: widget.ekubName,
          ekubRound: widget.ekubRound,
          ekubId: widget.ekubId,
          ekubAmount: total.toString(),
          selectedJoinOptions: widget.selectedJoinOptions,
          joinOption: widget.selectedJoinOption?.isNotEmpty == true
              ? widget.selectedJoinOption!.first.title
              : ' ',
          selectedJoinOption: widget.selectedJoinOption,
          joinAmount: widget.selectedAmount,
          type: widget.type,
        ),
      ),
    );

    if (mounted) {
      setState(() => _isContinuing = false);
    }
  }

  /// Directly calls the Telebirr mini-app payment endpoint and triggers the
  /// native bridge — mirrors the flow inside [PaymentScreen._handleTelebirr]
  /// when [_isFromTelebirrMiniApp] is true.
  Future<void> _directTelebirrMiniAppPayment(double total) async {
    final bool isPaymentType =
        (widget.type ?? '').trim().toLowerCase() == 'payment';
    final String ekubId = widget.ekubId ?? '';
    String bearerToken =
        await SecureStorageHelper.getAccessToken() ?? '';
    if (bearerToken.isEmpty) {
      bearerToken = _dataController.retrieveData<String>('accessToken') ?? '';
    }
    final String phoneNumber =
        _dataController.retrieveData<String>('phoneNumber')?.trim() ?? '';

    // Build the request payload (same structure as PaymentScreen._getReceiveCode)
    final data = <String, dynamic>{
      'paidAmount': total,
      'paymentMethod': 'telebirr',
      if (phoneNumber.isNotEmpty) 'phoneNumber': phoneNumber,
    };

    if (isPaymentType) {
      // lottery payment: build per-lottery paid amounts
      final lottery = <Map<String, dynamic>>[];
      if (widget.selectedJoinOptions != null &&
          widget.selectedJoinOptions!.isNotEmpty) {
        for (final item in widget.selectedJoinOptions!) {
          final paidAmount =
              double.tryParse(item.subtitle.replaceAll(',', '')) ?? 0;
          if (paidAmount <= 0) continue;
          lottery.add({'id': item.userIds, 'paidAmount': paidAmount});
        }
      } else if (widget.selectedJoinOption != null) {
        for (final item in widget.selectedJoinOption!) {
          final paidAmount =
              double.tryParse(item.subtitle.replaceAll(',', '')) ?? 0;
          if (paidAmount <= 0) continue;
          lottery.add({'id': item.title, 'paidAmount': paidAmount});
        }
      }
      data['lottery'] = lottery;
    } else {
      // join payment: build per-share equbers list
      final equbers = <Map<String, dynamic>>[];
      for (final item in widget.selectedJoinOption ?? []) {
        final double stake = _calculateStakeFromTitle(item.title);
        final double paid =
            double.tryParse(item.subtitle.replaceAll(',', '')) ?? 0;
        equbers.add({'stake': stake, 'paidAmount': paid});
      }
      data['equbers'] = equbers;
    }

    // Use mini-app endpoint (same as PaymentScreen._paymentRequestBaseUrl)
    final String url =
        (isPaymentType ? makePaymentMiniAppUrl : joinMiniAppEkubUrl) + ekubId;

    AppLogger.log(
      'Telebirr SuperApp direct pay | url=$url | total=$total | type=${widget.type}',
    );

    try {
      final dio = Dio();
      final response = await dio.post(
        url,
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $bearerToken'}),
      );

      if (response.statusCode == 200) {
        final responseData = response.data['data'];
        final dynamic orderResult = responseData?['orderResult'];
        final String rawRequest =
            (orderResult?['raw_request'] ?? '').toString().trim();

        AppLogger.log(
          'Telebirr SuperApp direct pay | raw_request length=${rawRequest.length}',
        );

        if (rawRequest.isEmpty) {
          AppLogger.error(
              'Telebirr SuperApp direct pay | raw_request is empty');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Payment failed: no raw_request')),
            );
          }
          return;
        }

        final detector = createTelebirrMiniAppDetector();
        final result = await detector.startTelebirrPayment(rawRequest);

        AppLogger.log(
          'Telebirr SuperApp direct pay | bridge result=${jsonEncode(result)}',
        );

        if (!mounted) return;
        if (result['success'] == true) {
          AppLogger.success(
              'Telebirr SuperApp direct pay | payment succeeded, navigating home');
          navigateToMainShell(context, initialIndex: 0);
        } else {
          AppLogger.error(
              'Telebirr SuperApp direct pay | bridge rejected: ${result['error'] ?? 'unknown'}');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  'Payment failed: ${result['error'] ?? 'unknown error'}'),
            ),
          );
        }
      } else {
        AppLogger.error(
            'Telebirr SuperApp direct pay | unexpected status=${response.statusCode}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Payment request failed')),
          );
        }
      }
    } on DioError catch (e) {
      AppLogger.error('Telebirr SuperApp direct pay | DioError: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment error: ${e.message}')),
        );
      }
    } catch (e) {
      AppLogger.error('Telebirr SuperApp direct pay | error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment error')),
        );
      }
    }
  }

  double _calculateStakeFromTitle(String title) {
    if (title == '1') return 100;
    if (title == '1/2') return 50;
    if (title.contains('/')) {
      final parts = title.split('/');
      if (parts.length == 2) {
        final num = double.tryParse(parts[0]) ?? 1;
        final den = double.tryParse(parts[1]) ?? 1;
        if (den != 0) return 100 * (num / den);
      }
    }
    return 100;
  }

  String _sharePercentageLabel(ListItem item) {
    if (item.title == '1') return AppKeys.full.tr(context);
    if (item.title == '1/2') return AppKeys.half.tr(context);
    if (item.title == '1/4') return AppKeys.quarter.tr(context);
    final parts = item.title.split('/');
    if (parts.length != 2) return AppKeys.full.tr(context);
    final numerator = double.tryParse(parts[0]) ?? 0;
    final denominator = double.tryParse(parts[1]) ?? 1;
    if (denominator == 0) return AppKeys.full.tr(context);
    final percentage = (numerator / denominator) * 100;
    return shareLabelFromStake(percentage, context);
  }

  String _paymentShareLabel(int index) {
    if (widget.selectedJoinOptions != null &&
        index < widget.selectedJoinOptions!.length) {
      return shareLabelFromStake(
          widget.selectedJoinOptions![index].stake, context);
    }
    return AppKeys.full.tr(context);
  }

  Widget _amountStepButton({
    required IconData icon,
    required VoidCallback? onPressed,
    bool filled = false,
  }) {
    if (filled) {
      return SizedBox(
        width: 44.w,
        height: 44.w,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: AppColors.primary,
            disabledBackgroundColor: AppColors.grey100,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10.r),
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: onPressed == null ? AppColors.lightNeutralGray : Colors.white,
          ),
        ),
      );
    }

    return SizedBox(
      width: 44.w,
      height: 44.w,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          side: BorderSide(
            color: onPressed == null
                ? AppColors.grey100
                : AppColors.primary.withOpacity(0.4),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10.r),
          ),
        ),
        child: Icon(
          icon,
          size: 20,
          color: onPressed == null ? AppColors.lightNeutralGray : AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildStakeCard({
    required BuildContext context,
    required int index,
    required ListItem item,
    required double currentAmount,
    required double step,
    required bool canDecrement,
    required bool canIncrement,
    required bool isSkipped,
    required bool isLockedAtZero,
  }) {
    final isPayment = widget.type == 'payment';
    final stakeTitle = isPayment
        ? item.title
        : '${AppKeys.yourShare.tr(context)} ${index + 1}';

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40.w,
                height: 40.w,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  isPayment
                      ? Icons.confirmation_number_outlined
                      : Icons.pie_chart_outline_rounded,
                  size: 20,
                  color: AppColors.primary,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPayment
                          ? AppKeys.lotteryNumber.tr(context)
                          : AppKeys.yourShare.tr(context),
                      style: AppTextStyles.captionMuted.copyWith(
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stakeTitle,
                      style: AppTextStyles.poppins60014.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8.r),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Text(
                  isPayment
                      ? _paymentShareLabel(index)
                      : _sharePercentageLabel(item),
                  style: AppTextStyles.poppins60011.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
              if (isPayment && isLockedAtZero) ...[
                SizedBox(width: 8.w),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: AppColors.earthySuccessGreen.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(
                    AppKeys.paid.tr(context),
                    style: AppTextStyles.captionMuted.copyWith(
                      color: AppColors.earthySuccessGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else if (isPayment && isSkipped) ...[
                SizedBox(width: 8.w),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(
                    '0 ETB',
                    style: AppTextStyles.captionMuted.copyWith(
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: 12.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(
                color: hasError[index]
                    ? Colors.red.shade300
                    : Colors.grey.shade200,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    AppKeys.amount.tr(context),
                    style: AppTextStyles.captionMuted.copyWith(
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
                Text(
                  '${numberFormat.format(currentAmount)} ETB',
                  style: AppTextStyles.poppins70014.copyWith(
                    color: isSkipped
                        ? AppColors.lightNeutralGray
                        : AppColors.black,
                  ),
                ),
              ],
            ),
          ),
          if (hasError[index]) ...[
            SizedBox(height: 6.h),
            Text(
              AppKeys.amountIsRequired.tr(context),
              style: AppTextStyles.captionMuted.copyWith(
                color: Colors.red.shade400,
              ),
            ),
          ],
          if (!isLockedAtZero) ...[
            SizedBox(height: 12.h),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _amountStepButton(
                  icon: Icons.remove_rounded,
                  onPressed:
                      canDecrement ? () => _decrementAmount(index) : null,
                ),
                SizedBox(width: 16.w),
                Column(
                  children: [
                    Text(
                      AppKeys.amount.tr(context),
                      style: AppTextStyles.captionMuted.copyWith(
                        color: Colors.grey.shade500,
                        fontSize: 10.sp,
                      ),
                    ),
                    Text(
                      numberFormat.format(step),
                      style: AppTextStyles.poppins60013.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                SizedBox(width: 16.w),
                _amountStepButton(
                  icon: Icons.add_rounded,
                  onPressed:
                      canIncrement ? () => _incrementAmount(index) : null,
                  filled: true,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final itemCount = widget.selectedJoinOption?.length ?? 0;
    final isPayment = widget.type == 'payment';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.black87,
            size: 18,
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppKeys.payment.tr(context),
              style: AppTextStyles.poppins60014,
            ),
            Text(
              AppKeys.paymentArrangement.tr(context),
              style: AppTextStyles.captionMuted.copyWith(
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 24.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isPayment && itemCount > 0) ...[
                Text(
                  AppKeys.lotteryNumbers.tr(context),
                  style: AppTextStyles.poppins60014.copyWith(
                    color: AppColors.richDeepGreen,
                  ),
                ),
                SizedBox(height: 12.h),
              ] else if (!isPayment) ...[
                Text(
                  AppKeys.yourShare.tr(context),
                  style: AppTextStyles.poppins60014.copyWith(
                    color: AppColors.richDeepGreen,
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              ListView.builder(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                itemCount: itemCount,
                itemBuilder: (context, index) {
                  final item = widget.selectedJoinOption![index];
                  final currentAmount = _parseAmount(controllers[index].text);
                  final step = stepAmounts[index];
                  final isLockedAtZero = _isFullyPaid(index);
                  final canDecrement = !isLockedAtZero && currentAmount > 0;
                  final canIncrement = _canIncrement(index);
                  final isSkipped = !isLockedAtZero && currentAmount == 0;

                  return _buildStakeCard(
                    context: context,
                    index: index,
                    item: item,
                    currentAmount: currentAmount,
                    step: step,
                    canDecrement: canDecrement,
                    canIncrement: canIncrement,
                    isSkipped: isSkipped,
                    isLockedAtZero: isLockedAtZero,
                  );
                },
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F8FA),
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          AppKeys.totalTobePaid.tr(context),
                          style: AppTextStyles.poppins60014,
                        ),
                        Text(
                          '${numberFormat.format(totalTobePaid)} ETB',
                          style: AppTextStyles.poppins70014.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    if (widget.expectedAmount != null) ...[
                      SizedBox(height: 8.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppKeys.expectedTotal.tr(context),
                            style: AppTextStyles.captionMuted,
                          ),
                          Text(
                            '${numberFormat.format(widget.expectedAmount)} ETB',
                            style: AppTextStyles.captionMuted,
                          ),
                        ],
                      ),
                      SizedBox(height: 4.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppKeys.remainingAmount.tr(context),
                            style: AppTextStyles.captionMuted,
                          ),
                          Text(
                            '${numberFormat.format((widget.expectedAmount! - totalTobePaid).clamp(0, double.infinity))} ETB',
                            style: AppTextStyles.captionMuted.copyWith(
                              color: totalTobePaid > widget.expectedAmount! ? Colors.red : null,
                            ),
                          ),
                        ],
                      ),
                      if (totalTobePaid > widget.expectedAmount!) ...[
                        SizedBox(height: 6.h),
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8.r),
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, size: 16, color: Colors.blue.shade800),
                              SizedBox(width: 6.w),
                              Expanded(
                                child: Text(
                                  '${AppKeys.excessAmount.tr(context)}: ${numberFormat.format(totalTobePaid - widget.expectedAmount!)} ETB',
                                  style: AppTextStyles.captionMuted.copyWith(
                                    color: Colors.blue.shade800,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (totalTobePaid > 0 && totalTobePaid < widget.expectedAmount!) ...[
                        SizedBox(height: 6.h),
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8.r),
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, size: 16, color: Colors.blue.shade700),
                              SizedBox(width: 6.w),
                              Expanded(
                                child: Text(
                                  AppKeys.payingLessThanExpected.tr(context),
                                  style: AppTextStyles.captionMuted.copyWith(
                                    color: Colors.blue.shade700,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    if (_showZeroTotalError) ...[
                      SizedBox(height: 6.h),
                      Text(
                        AppKeys.selectAtLeastOnePaymentAmount.tr(context),
                        style: AppTextStyles.captionMuted.copyWith(
                          color: Colors.red.shade400,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: 20.h),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48.h,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                        ),
                        onPressed: _isContinuing
                            ? null
                            : () {
                                if (Navigator.canPop(context)) {
                                  Navigator.pop(context);
                                } else {
                                  navigateToMainShell(context);
                                }
                              },
                        child: Text(
                          AppKeys.cancel.tr(context),
                          style: AppTextStyles.poppins60014
                              .copyWith(color: AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: SizedBox(
                      height: 48.h,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                        ),
                        onPressed: _isContinuing ? null : validateAndContinue,
                        child: _isContinuing
                            ? SizedBox(
                                width: 22.w,
                                height: 22.w,
                                child: const CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                AppKeys.lblContinue.tr(context),
                                style: AppTextStyles.poppins60014
                                    .copyWith(color: AppColors.white),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
