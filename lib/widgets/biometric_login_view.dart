import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:helloequb/utils/app_localizations.dart';
import 'package:helloequb/utils/colors_constant.dart';
import 'package:helloequb/utils/lang_constants.dart';
import 'package:helloequb/utils/style_constants.dart';

/// The login screen shown while biometric login is enabled.
class BiometricLoginView extends StatefulWidget {
  const BiometricLoginView({
    super.key,
    required this.name,
    required this.account,
    required this.busy,
    required this.errorMessage,
    required this.onScan,
    required this.onUsePin,
  });

  final String name;

  /// Phone number or email; shown partly hidden.
  final String account;
  final bool busy;
  final String errorMessage;
  final VoidCallback onScan;
  final VoidCallback onUsePin;

  @override
  State<BiometricLoginView> createState() => _BiometricLoginViewState();
}

class _BiometricLoginViewState extends State<BiometricLoginView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  String get _maskedAccount {
    final value = widget.account;
    final at = value.indexOf('@');
    if (at > 1) return '${value[0]}•••${value.substring(at)}';
    if (value.length < 8) return value;
    return '${value.substring(0, value.length - 6)}••••'
        '${value.substring(value.length - 2)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            // Opaque stops: fading from a translucent colour leaves a band.
            colors: [
              Color.alphaBlend(
                  AppColors.primary.withOpacity(0.14), AppColors.white),
              AppColors.white,
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            // Scrolls on short screens instead of overflowing.
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(child: _content(context)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Image.asset('assets/splash.png', height: 120.h),
          const Spacer(),
          Text(
            AppKeys.welcomeBack.tr(context),
            textAlign: TextAlign.center,
            style: AppTextStyles.poppins40014
                .copyWith(color: AppColors.grey600),
          ),
          if (widget.name.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.name,
              textAlign: TextAlign.center,
              style: AppTextStyles.poppins60016.copyWith(fontSize: 26),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            _maskedAccount,
            textAlign: TextAlign.center,
            style: AppTextStyles.poppins40014
                .copyWith(color: AppColors.grey600),
          ),
          const Spacer(),
          Center(child: _scanButton(context)),
          const SizedBox(height: 12),
          Text(
            AppKeys.biometricTap.tr(context),
            textAlign: TextAlign.center,
            style: AppTextStyles.poppins60014
                .copyWith(color: AppColors.primary),
          ),
          if (widget.errorMessage.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              widget.errorMessage,
              textAlign: TextAlign.center,
              style: AppTextStyles.error.copyWith(color: AppColors.red),
            ),
          ],
          const Spacer(flex: 2),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: widget.busy ? null : widget.onUsePin,
              icon: const Icon(Icons.dialpad_rounded,
                  size: 20, color: AppColors.primary),
              label: Text(
                AppKeys.loginWithPinOption.tr(context),
                style: AppTextStyles.poppins60014
                    .copyWith(color: AppColors.primary),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(
                    color: AppColors.primary.withOpacity(0.5), width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scanButton(BuildContext context) {
    return Semantics(
      button: true,
      label: AppKeys.biometricLogin.tr(context),
      child: GestureDetector(
        onTap: widget.busy ? null : widget.onScan,
        child: SizedBox(
          width: 160,
          height: 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // A ring that spreads out from the button and fades.
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, __) => Container(
                  width: 96 + 64 * _pulse.value,
                  height: 96 + 64 * _pulse.value,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary
                        .withOpacity(0.22 * (1 - _pulse.value)),
                  ),
                ),
              ),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: widget.busy
                    ? const Padding(
                        padding: EdgeInsets.all(30),
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: AppColors.white,
                        ),
                      )
                    : const Icon(Icons.fingerprint,
                        size: 54, color: AppColors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
