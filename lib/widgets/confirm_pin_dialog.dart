import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:helloequb/utils/app_localizations.dart';
import 'package:helloequb/utils/colors_constant.dart';
import 'package:helloequb/utils/lang_constants.dart';
import 'package:helloequb/utils/style_constants.dart';

/// Asks for the PIN before biometric login is turned on.
/// Resolves to null if the user backs out.
Future<String?> showConfirmPinDialog(BuildContext context) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => const ConfirmPinDialog(),
    transitionBuilder: (_, animation, __, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.85, end: 1).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        ),
        child: child,
      ),
    ),
  );
}

class ConfirmPinDialog extends StatefulWidget {
  const ConfirmPinDialog({super.key});

  @override
  State<ConfirmPinDialog> createState() => _ConfirmPinDialogState();
}

class _ConfirmPinDialogState extends State<ConfirmPinDialog> {
  final _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _controller.text.trim();
    if (pin.isNotEmpty) Navigator.pop(context, pin);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);

    return Dialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: _FingerprintBadge()),
              const SizedBox(height: 18),
              Text(
                AppKeys.biometricLogin.tr(context),
                textAlign: TextAlign.center,
                style: AppTextStyles.poppins60016.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 6),
              Text(
                AppKeys.biometricEnterPin.tr(context),
                textAlign: TextAlign.center,
                style: AppTextStyles.poppins40014
                    .copyWith(color: AppColors.grey600),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _controller,
                autofocus: true,
                obscureText: _obscure,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTextStyles.poppins60016
                    .copyWith(fontSize: 20, letterSpacing: 6),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.primary.withOpacity(0.06),
                  // Balances the eye button so the digits stay centred.
                  prefixIcon: const SizedBox(width: 48),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: AppColors.grey600,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: radius,
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: radius,
                    borderSide: const BorderSide(
                        color: AppColors.primary, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _controller.text.isEmpty ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor:
                        AppColors.primary.withOpacity(0.35),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: radius),
                  ),
                  child: Text(
                    AppKeys.lblContinue.tr(context),
                    style: AppTextStyles.onPrimaryBold,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  AppKeys.cancel.tr(context),
                  style: AppTextStyles.poppins60014
                      .copyWith(color: AppColors.grey600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FingerprintBadge extends StatelessWidget {
  const _FingerprintBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 92,
      height: 92,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withOpacity(0.12),
      ),
      child: const DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.primary,
        ),
        child: Icon(Icons.fingerprint, size: 44, color: AppColors.white),
      ),
    );
  }
}
