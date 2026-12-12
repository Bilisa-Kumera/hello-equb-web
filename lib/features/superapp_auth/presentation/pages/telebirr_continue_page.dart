import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:helloequb/core/api_url.dart';
import 'package:helloequb/core/logging/app_logger.dart';
import 'package:helloequb/core/cbebirr_plus/cbebirr_plus_bridge.dart';
import 'package:helloequb/core/superapp/superapp_bridge.dart';
import 'package:helloequb/core/telebirr/telebirr.dart';
import 'package:helloequb/features/superapp_auth/config/superapp_auth_config.dart';
import 'package:helloequb/features/superapp_auth/data/repositories/superapp_auth_repository_impl.dart';
import 'package:helloequb/features/superapp_auth/domain/usecases/attempt_superapp_auto_login.dart';
import 'package:helloequb/features/superapp_auth/presentation/bloc/superapp_auth_bloc.dart';
import 'package:helloequb/features/superapp_auth/presentation/bloc/superapp_auth_event.dart';
import 'package:helloequb/features/superapp_auth/presentation/bloc/superapp_auth_state.dart';
import 'package:helloequb/utils/colors_constant.dart';
import 'package:helloequb/utils/style_constants.dart';
import 'package:helloequb/utils/getx_storage_custom.dart';

SuperAppAuthRepositoryImpl _createSuperAppRepo(SuperAppAuthConfig cfg) {
  final override = cfg.apiBaseUrlOverride;
  final isGateway = override != null &&
      (override.contains('/gateway') || override.contains('196.188.'));
  final apiBase = (!isGateway && override != null && override.isNotEmpty)
      ? override
      : '$baseUrl/';
  return SuperAppAuthRepositoryImpl(
    apiBaseUrl: apiBase,
    tokenExchangePath: cfg.tokenExchangePath,
    profilePath: cfg.profilePath,
    telebirrGatewayAuthTokenUrl: cfg.telebirrGatewayAuthTokenUrl,
    cbeBirrPlusAutoLoginUrl: cfg.cbeBirrPlusAutoLoginUrl,
  );
}

// ─── Step types ──────────────────────────────────────────────────────────────

enum _StepStatus { idle, loading, success, error }

class _LogStep {
  _LogStep(this.label);
  final String label;
  _StepStatus status = _StepStatus.idle;
  String? detail;
}

// ─── Token gate page ─────────────────────────────────────────────────────────

class TelebirrContinuePage extends StatelessWidget {
  const TelebirrContinuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final cfg = SuperAppAuthConfig.fromEnv();
    return _TelebirrTokenGateView(
      cfg: cfg,
      repo: _createSuperAppRepo(cfg),
    );
  }
}

class _TelebirrTokenGateView extends StatefulWidget {
  const _TelebirrTokenGateView({required this.cfg, required this.repo});

  final SuperAppAuthConfig cfg;
  final SuperAppAuthRepositoryImpl repo;

  @override
  State<_TelebirrTokenGateView> createState() => _TelebirrTokenGateViewState();
}

class _TelebirrTokenGateViewState extends State<_TelebirrTokenGateView> {
  final List<_LogStep> _steps = [];
  String? _error;
  bool _canRetry = false;
  bool _isAuthenticating = true;
  bool _isFromCbeBirr = false;

  @override
  void initState() {
    super.initState();
    _steps.addAll([
      _LogStep('Connecting to Telebirr bridge'),
      _LogStep('Getting app token from Telebirr'),
      _LogStep('Authenticating with Hello Equb'),
      _LogStep('Redirecting to app'),
    ]);
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAutoLogin());
  }

  void _updateStep(int index, _StepStatus status, {String? detail}) {
    if (!mounted) return;
    setState(() {
      _steps[index].status = status;
      if (detail != null) _steps[index].detail = detail;
    });
  }

  Future<void> _runAutoLogin() async {
    if (!mounted) return;
    setState(() {
      _error = null;
      _canRetry = false;
      _isAuthenticating = true;
      _isFromCbeBirr = false;
      for (final s in _steps) {
        s.status = _StepStatus.idle;
        s.detail = null;
      }
    });

    // ── CBE Birr Plus early check ─────────────────────────────────────────────
    final cbeBridge = createCbeBirrPlusBridge();
    if (cbeBridge.isAvailable) {
      AppLogger.log('CBEBirr Plus detected on Telebirr page');
      final loggedIn =
          DataController().retrieveData<bool>('isLoggedIn') == true;
      if (!mounted) return;
      if (loggedIn) {
        context.go('/home');
      } else {
        context.go('/login');
      }
      return;
    }

    final bridge = createSuperAppBridge();
    final telebirrDetector = createTelebirrMiniAppDetector();
    if (!bridge.isAvailable && !telebirrDetector.isTelebirrMiniApp()) {
      AppLogger.log('Normal browser detected; redirecting to login');
      if (!mounted) return;
      context.go('/login');
      return;
    }

    // Check if already authenticated with an existing access token
    final alreadyLoggedIn =
        DataController().retrieveData<bool>('isLoggedIn') == true;
    final existingToken =
        DataController().retrieveData<String>('accessToken')?.trim() ?? '';
    if (alreadyLoggedIn && existingToken.isNotEmpty) {
      AppLogger.log('Telebirr: already logged in; redirecting to home');
      DataController().storeData('isFromTelebirrMiniApp', true);
      DataController().storeData('isCbeBirr', false);
      _updateStep(0, _StepStatus.success, detail: 'Bridge connected');
      _updateStep(1, _StepStatus.success, detail: 'Session active');
      _updateStep(2, _StepStatus.success, detail: 'Already authenticated');
      _updateStep(3, _StepStatus.success, detail: 'Redirecting to home');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      final hasJoined =
          DataController().retrieveData<bool>('hasJoinedEqubs') ?? false;
      context.go(hasJoined ? '/my-equbs' : '/home');
      return;
    }

    if (widget.cfg.merchantAppId.trim().isEmpty) {
      setState(() => _error =
          'Missing merchant app id (set MERCHANT_APP_ID via --dart-define).');
      setState(() => _isAuthenticating = false);
      return;
    }

    // ── Step 0: wait for bridge ───────────────────────────────────────────────
    _updateStep(0, _StepStatus.loading);
    AppLogger.log('Telebirr: waiting for bridge');
    final bridgeOk = await bridge.waitUntilAvailable(
      timeout: const Duration(seconds: 30),
      pollInterval: const Duration(milliseconds: 140),
    );
    if (!mounted) return;
    if (!bridgeOk) {
      _updateStep(0, _StepStatus.error, detail: 'Bridge not found after 30 s');
      AppLogger.log('No Telebirr bridge detected; redirecting to login');
      context.go('/login');
      return;
    }
    _updateStep(0, _StepStatus.success, detail: 'Bridge connected');

    // ── Step 1: get app token ─────────────────────────────────────────────────
    _updateStep(1, _StepStatus.loading);
    AppLogger.log('Telebirr: requesting app token');
    String appToken;
    try {
      appToken = await widget.repo.getMiniAppToken(
        merchantAppId: widget.cfg.merchantAppId.trim(),
      );
      if (!mounted) return;
      _updateStep(1, _StepStatus.success,
          detail: 'Received ${appToken.length} chars');
      AppLogger.success('Telebirr app token received (len=${appToken.length})');
    } catch (e) {
      AppLogger.error('Telebirr get token failed: $e');
      if (!mounted) return;
      _updateStep(1, _StepStatus.error, detail: e.toString());
      setState(() {
        _error = 'Failed to get Telebirr token.\n$e';
        _canRetry = true;
        _isAuthenticating = false;
      });
      return;
    }

    // ── Step 2: backend auto-login ────────────────────────────────────────────
    _updateStep(2, _StepStatus.loading);
    AppLogger.log('Telebirr: sending token to Hello Equb backend');
    try {
      await widget.repo.autoLoginTelebirrMiniApp(appToken: appToken);
      if (!mounted) return;
      _updateStep(2, _StepStatus.success, detail: 'Login successful');
      AppLogger.success('Telebirr backend auto-login completed');
    } catch (e) {
      AppLogger.error('Telebirr backend login failed: $e');
      if (!mounted) return;
      _updateStep(2, _StepStatus.error, detail: e.toString());
      setState(() {
        _error = 'Login failed.\n$e';
        _canRetry = true;
        _isAuthenticating = false;
      });
      return;
    }

    // ── Step 3: navigate ──────────────────────────────────────────────────────
    _updateStep(3, _StepStatus.success, detail: 'Redirecting to home');
    AppLogger.success('Telebirr: auto-login complete, navigating to /home');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    final hasJoined =
        DataController().retrieveData<bool>('hasJoinedEqubs') ?? false;
    context.go(hasJoined ? '/my-equbs' : '/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 420.w),
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 22.w, vertical: 32.h),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _TelebirrLogo(),
                SizedBox(height: 18.h),
                Text(
                  'Continue with telebirr',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.poppins70022
                      .copyWith(color: AppColors.deepForestGreen),
                ),
                SizedBox(height: 6.h),
                Text(
                  'Setting up your Hello Equb session...',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.subtitleMuted,
                ),
                SizedBox(height: 20.h),
                if (_isFromCbeBirr) ...[
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(16.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      border: Border.all(color: const Color(0xFFFFB300)),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.account_balance_wallet_rounded,
                            size: 36.sp, color: const Color(0xFFFFB300)),
                        SizedBox(height: 8.h),
                        Text(
                          'This is rendering from CBE Birr Plus',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.poppins60014
                              .copyWith(color: const Color(0xFF7B5800)),
                        ),
                        SizedBox(height: 14.h),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => context.go('/cbebirr'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.deepForestGreen,
                              foregroundColor: AppColors.white,
                              padding: EdgeInsets.symmetric(vertical: 14.h),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8.r),
                              ),
                            ),
                            child: const Text('Navigate to CBE Birr'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  if (_isAuthenticating && _error == null) ...[
                    SizedBox(
                      height: 28.w,
                      width: 28.w,
                      child: const CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ],
                  if (_error != null) ...[
                    SizedBox(height: 14.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(12.w),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        border: Border.all(color: Colors.red.shade200),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.poppins40013.copyWith(
                          color: Colors.red.shade700,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (_canRetry) ...[
                      SizedBox(height: 10.h),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _runAutoLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.deepForestGreen,
                            foregroundColor: AppColors.white,
                            padding: EdgeInsets.symmetric(vertical: 14.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8.r),
                            ),
                          ),
                          child: const Text('Retry'),
                        ),
                      ),
                    ],
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Telebirr Mini-App Login Page (phone-confirmation flow) ──────────────────

class TelebirrMiniAppLoginPage extends StatelessWidget {
  const TelebirrMiniAppLoginPage({super.key, required this.appToken});

  final String appToken;

  @override
  Widget build(BuildContext context) {
    final cfg = SuperAppAuthConfig.fromEnv();
    final repo = _createSuperAppRepo(cfg);

    return BlocProvider(
      create: (_) => SuperAppAuthBloc(
        attemptAutoLogin: AttemptSuperAppAutoLogin(repo),
        isSuperAppAvailable: () => repo.isSuperAppAvailable,
      ),
      child: _TelebirrMiniAppLoginView(appToken: appToken),
    );
  }
}

class _TelebirrMiniAppLoginView extends StatefulWidget {
  const _TelebirrMiniAppLoginView({required this.appToken});

  final String appToken;

  @override
  State<_TelebirrMiniAppLoginView> createState() =>
      _TelebirrMiniAppLoginViewState();
}

class _TelebirrMiniAppLoginViewState extends State<_TelebirrMiniAppLoginView> {
  late final TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    final savedPhoneNumber =
        DataController().retrieveData<String>('phoneNumber')?.trim() ?? '';
    _phoneController = TextEditingController(text: savedPhoneNumber);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startLogin(context);
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SuperAppAuthBloc, SuperAppAuthState>(
      listener: (context, state) {
        if (state is SuperAppAuthSuccess) {
          AppLogger.log('navigate to dashboard');
          final hasJoined =
              DataController().retrieveData<bool>('hasJoinedEqubs') ?? false;
          context.go(hasJoined ? '/my-equbs' : '/home');
        }
      },
      builder: (context, state) {
        final isLoading = state is SuperAppAuthInProgress;
        final error = state is SuperAppAuthFailure ? state.message : null;

        return Scaffold(
          backgroundColor: AppColors.white,
          body: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 420.w),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 22.w),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _TelebirrLogo(),
                    SizedBox(height: 18.h),
                    Text(
                      'Continue with telebirr',
                      textAlign: TextAlign.center,
                    style: AppTextStyles.poppins70022
                        .copyWith(color: AppColors.deepForestGreen),
                    ),
                    SizedBox(height: 10.h),
                    Text(
                      'Signing you in with Telebirr...',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMedium,
                    ),
                    SizedBox(height: 12.h),
                    if (error != null) ...[
                      Text(
                        error,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.poppins40013
                            .copyWith(color: Colors.red.shade700),
                      ),
                      SizedBox(height: 10.h),
                    ],
                    if (isLoading || error == null)
                      Column(
                        children: [
                          SizedBox(
                            height: 18.h,
                            width: 18.h,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                          SizedBox(height: 12.h),
                          Text(
                            'Redirecting to home...',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.sp,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    if (error != null)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed:
                              isLoading ? null : () => _startLogin(context),
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 12.h),
                            child: const Text('Retry'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _startLogin(BuildContext context) {
    AppLogger.log(
      'Starting Telebirr backend login phone=${_phoneController.text.trim()} tokenLen=${widget.appToken.length}',
    );
    context.read<SuperAppAuthBloc>().add(
          SuperAppAuthStarted(
            appToken: widget.appToken,
            phoneNumber: _phoneController.text,
          ),
        );
  }
}

// ─── Shared widgets ───────────────────────────────────────────────────────────

class _StepLogPanel extends StatelessWidget {
  const _StepLogPanel({required this.steps});

  final List<_LogStep> steps;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(8.r),
        color: const Color(0xFFF7F7F7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: steps.map((s) => _StepRow(step: s)).toList(),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});

  final _LogStep step;

  @override
  Widget build(BuildContext context) {
    final Widget leading;
    final Color labelColor;

    switch (step.status) {
      case _StepStatus.loading:
        leading = SizedBox(
          width: 16.sp,
          height: 16.sp,
          child: const CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.deepForestGreen,
          ),
        );
        labelColor = AppColors.deepForestGreen;
        break;
      case _StepStatus.success:
        leading = Icon(Icons.check_circle_rounded,
            size: 16.sp, color: Colors.green.shade600);
        labelColor = Colors.green.shade700;
        break;
      case _StepStatus.error:
        leading =
            Icon(Icons.error_rounded, size: 16.sp, color: Colors.red.shade600);
        labelColor = Colors.red.shade700;
        break;
      case _StepStatus.idle:
      default:
        leading = Icon(Icons.radio_button_unchecked_rounded,
            size: 16.sp, color: Colors.black26);
        labelColor = Colors.black38;
        break;
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 20.w, child: Center(heightFactor: 1, child: leading)),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.label,
                  style: AppTextStyles.poppins50013.copyWith(color: labelColor),
                ),
                if (step.detail != null)
                  Padding(
                    padding: EdgeInsets.only(top: 2.h),
                    child: Text(
                      step.detail!,
                      style: AppTextStyles.poppins40011.copyWith(
                        color: labelColor.withOpacity(0.75),
                        height: 1.3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Displays a token value with a copy-to-clipboard button.
class _TokenPanel extends StatelessWidget {
  const _TokenPanel({required this.title, required this.token});

  final String title;
  final String token;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: token));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Token copied to clipboard'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.deepForestGreen.withOpacity(0.35)),
        borderRadius: BorderRadius.circular(8.r),
        color: AppColors.deepForestGreen.withOpacity(0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyles.poppins60012
                      .copyWith(color: Colors.black54),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _copy(context),
                child: Padding(
                  padding: EdgeInsets.all(4.w),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded,
                          size: 16.sp, color: AppColors.deepForestGreen),
                      SizedBox(width: 4.w),
                      Text(
                        'Copy',
                        style: AppTextStyles.poppins60011
                            .copyWith(color: AppColors.deepForestGreen),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          SelectableText(
            token,
            style: AppTextStyles.caption.copyWith(
              fontFamily: 'monospace',
              color: AppColors.deepForestGreen,
              height: 1.35,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            '${token.length} chars',
            style: AppTextStyles.captionSmall.copyWith(color: Colors.black38),
          ),
        ],
      ),
    );
  }
}

class _TelebirrLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/telebirr.png',
      width: 110.w,
      height: 110.w,
      errorBuilder: (_, __, ___) => Icon(
        Icons.account_balance_wallet,
        size: 90.sp,
        color: AppColors.deepForestGreen,
      ),
    );
  }
}
class _DiagnosticsPanel extends StatelessWidget {
  const _DiagnosticsPanel({required this.diag});

  final Map<String, String> diag;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.w),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(8.r),
        color: const Color(0xFFF7F7F7),
      ),
      child: SelectableText(
        diag.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
        style: AppTextStyles.poppins40011
            .copyWith(fontFamily: 'monospace', height: 1.25),
      ),
    );
  }
}

// ─── Auth call inspector panel ────────────────────────────────────────────────

class _AuthCallPanel extends StatelessWidget {
  const _AuthCallPanel({
    required this.apiUrl,
    required this.requestBody,
    this.responseBody,
  });

  final String apiUrl;
  final Map<String, dynamic> requestBody;
  final Map<String, dynamic>? responseBody;

  static const _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  String _prettyJson(Map<String, dynamic> map) {
    final buffer = StringBuffer('{\n');
    final entries = map.entries.toList();
    for (var i = 0; i < entries.length; i++) {
      final key = entries[i].key;
      var value = entries[i].value;
      if (value is String && value.length > 60) {
        value = '${value.substring(0, 60)}…';
      }
      final comma = i < entries.length - 1 ? ',' : '';
      buffer.writeln('  "$key": "$value"$comma');
    }
    buffer.write('}');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.deepForestGreen.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(8.r),
        color: const Color(0xFFF2F8F4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader(label: 'API', value: 'POST'),
          _MonoBlock(text: apiUrl),
          const _Divider(),
          const _SectionHeader(label: 'Headers', value: ''),
          _MonoBlock(
            text: _headers.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
          ),
          const _Divider(),
          const _SectionHeader(label: 'Request body', value: ''),
          _MonoBlock(text: _prettyJson(requestBody)),
          const _Divider(),
          _SectionHeader(
            label: 'Response',
            value: responseBody == null ? 'pending…' : '200 OK',
            valueColor: responseBody == null
                ? Colors.black38
                : Colors.green.shade700,
          ),
          if (responseBody != null)
            _MonoBlock(text: _prettyJson(responseBody!)),
          if (responseBody == null)
            Padding(
              padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 10.h),
              child: SizedBox(
                height: 12.h,
                width: 12.h,
                child: const CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: AppColors.deepForestGreen,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 2.h),
      child: Row(
        children: [
          Text(
            label,
            style: AppTextStyles.captionSmall.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.deepForestGreen,
              letterSpacing: 0.5,
            ),
          ),
          if (value.isNotEmpty) ...[
            SizedBox(width: 6.w),
            Text(
              value,
              style: AppTextStyles.statusBadge
                  .copyWith(color: valueColor ?? Colors.black54),
            ),
          ],
        ],
      ),
    );
  }
}

class _MonoBlock extends StatelessWidget {
  const _MonoBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 2.h, 12.w, 8.h),
      child: SelectableText(
        text,
        style: AppTextStyles.captionSmall.copyWith(
          fontFamily: 'monospace',
          color: Colors.black87,
          height: 1.45,
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, thickness: 1, color: Colors.black.withOpacity(0.06));
  }
}
