import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:helloequb/core/api_url.dart';
import 'package:helloequb/core/biometric/biometric_auth_service.dart';
import 'package:helloequb/utils/api_error_message.dart';
import 'package:helloequb/utils/app_localizations.dart';
import 'package:helloequb/utils/colors_constant.dart';
import 'package:helloequb/utils/custom_snack_bar.dart';
import 'package:helloequb/utils/getx_storage_custom.dart';
import 'package:helloequb/utils/lang_constants.dart';
import 'package:helloequb/utils/secure_storage.dart';
import 'package:helloequb/utils/style_constants.dart';
import 'package:helloequb/widgets/confirm_pin_dialog.dart';

/// Profile switch for biometric login. Hidden where biometrics can't be used.
class BiometricSettingTile extends StatefulWidget {
  const BiometricSettingTile({super.key});

  @override
  State<BiometricSettingTile> createState() => _BiometricSettingTileState();
}

class _BiometricSettingTileState extends State<BiometricSettingTile> {
  bool _available = false;
  bool _enabled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final available = await BiometricAuthService.isAvailable();
    final enabled = await BiometricAuthService.isEnabled();
    if (!mounted) return;
    setState(() {
      _available = available;
      _enabled = enabled;
    });
  }

  Future<void> _toggle(bool value) async {
    setState(() => _busy = true);
    if (value) {
      await _enable();
    } else {
      await BiometricAuthService.disable();
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _enable() async {
    final data = DataController();
    var identifier =
        (data.retrieveData<String>('phoneNumber') ?? '').trim();
    if (identifier.isEmpty) {
      identifier = (data.retrieveData<String>('email') ?? '').trim();
    }

    final pin = await showConfirmPinDialog(context);
    if (pin == null || pin.isEmpty || !mounted) return;

    // Check the PIN with the server so a wrong one is never stored.
    final String userId;
    try {
      final response = await Dio().post(
        loginUrl,
        data: {'phoneNumber': identifier, 'password': pin},
      );
      final body = response.data as Map;
      final inner = body['data'] is Map ? body['data'] as Map : body;
      final user = (body['user'] ?? inner['user']) as Map;
      userId = user['id'].toString();

      // This was a real login, so keep the newest session tokens.
      final access = body['accessToken'] ?? inner['accessToken'];
      final refresh = body['refreshToken'] ?? inner['refreshToken'];
      if (access != null) {
        await SecureStorageHelper.saveAccessToken(access.toString());
      }
      if (refresh != null) {
        await SecureStorageHelper.saveRefreshToken(refresh.toString());
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context, apiErrorMessage(e), AppColors.red);
      }
      return;
    }
    if (!mounted) return;

    final confirmed = await BiometricAuthService.authenticate(
      AppKeys.biometricReason.tr(context),
    );
    if (!confirmed) return;

    try {
      await BiometricAuthService.save(BiometricCredentials(
          userId: userId, identifier: identifier, pin: pin));
    } catch (e) {
      await BiometricAuthService.disable();
      if (mounted) {
        CustomSnackBar.show(context, e.toString(), AppColors.red);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();

    return Column(
      children: [
        Divider(height: 1, thickness: 0.6, color: Colors.grey.shade200),
        SwitchListTile.adaptive(
          value: _enabled,
          onChanged: _busy ? null : _toggle,
          activeColor: AppColors.primary,
          secondary: const Icon(Icons.fingerprint, color: AppColors.primary),
          title: Text(
            AppKeys.biometricLogin.tr(context),
            style: AppTextStyles.poppins50014,
          ),
        ),
      ],
    );
  }
}
