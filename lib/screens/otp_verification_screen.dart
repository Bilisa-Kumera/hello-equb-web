// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:helloequb/utils/colors_constant.dart';
import 'package:flutter/material.dart';
import 'package:helloequb/core/api_url.dart';
import 'package:helloequb/screens/reset_password.dart';
import 'package:helloequb/screens/signup_screen.dart';
import 'package:helloequb/utils/app_localizations.dart';
import 'package:helloequb/utils/custom_button.dart';
import 'package:helloequb/utils/custom_progress_screen.dart';
import 'package:helloequb/utils/lang_constants.dart';
import 'package:helloequb/utils/style_constants.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;
  final bool isForget;

  const OtpVerificationScreen({
    super.key,
    required this.phoneNumber,
    required this.isForget,
  });

  @override
  _OtpVerificationScreenState createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  String _otpCode = '';
  bool showError = false;
  String _errorMessage = 'Incorrect OTP, please try again.';
  bool isCountingDown = false;
  int countdown = 20;
  Timer? timer;
  final Dio dio = Dio();
  final TextEditingController _otpController = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void startCountdown() {
    setState(() {
      isCountingDown = true;
      countdown = 20;
    });

    timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        countdown--;
      });
      if (countdown == 0) {
        timer.cancel();
        setState(() {
          isCountingDown = false;
        });
      }
    });
  }

  Future<void> submit(BuildContext context) async {
    showDialog(
      context: context,
      builder: (context) => const WaitingProgressPage(),
    );

    try {
      final response = widget.isForget
          ? await dio.post(
              forgetPasswordUrl,
              data: {"phoneNumber": widget.phoneNumber, "otpLength": 6},
              options: Options(
                headers: {"Content-Type": "application/json"},
              ),
            )
          : await dio.post(
              sendOtpUrl,
              data: {"to": widget.phoneNumber, "otpLength": 6},
              options: Options(
                headers: {"Content-Type": "application/json"},
              ),
            );
      Navigator.pop(context);

      if (response.statusCode == 200) {
        startCountdown();
      }
    } catch (error) {
      Navigator.pop(context);
    }
  }

  Future<void> _verifyOtp() async {
    // New app uses 6-digit OTPs; still accept 4 for any leftover 4-digit codes.
    if (_otpCode.length != 6 && _otpCode.length != 4) {
      setState(() {
        showError = true;
      });
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const WaitingProgressPage(),
    );

    try {
      final response = await dio.post(
        verifyOtpUrl,
        data: {
          "to": widget.phoneNumber,
          "phoneNumber": widget.phoneNumber,
          "otp": _otpCode,
          "purpose": widget.isForget ? "reset" : "register",
        },
        options: Options(
          headers: {"Content-Type": "application/json"},
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (!mounted) return;
      Navigator.pop(context);

      final verified = response.statusCode == 200 &&
          (response.data['verified'] == true ||
              response.data['status'] == 'success');

      if (!verified) {
        final serverMsg = response.data is Map
            ? response.data['message']?.toString()
            : null;
        setState(() {
          showError = true;
          _errorMessage = (serverMsg != null && serverMsg.isNotEmpty)
              ? serverMsg
              : 'Incorrect OTP, please try again.';
        });
        return;
      }

      if (!widget.isForget) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                SignUpScreen(phoneNumber: widget.phoneNumber),
          ),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => ResetPassword(otp: _otpCode)),
        );
      }
    } on DioException catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      final serverMsg = e.response?.data is Map
          ? e.response?.data['message']?.toString()
          : null;
      setState(() {
        showError = true;
        _errorMessage = (serverMsg != null && serverMsg.isNotEmpty)
            ? serverMsg
            : 'Incorrect OTP, please try again.';
      });
    } catch (_) {
      if (!mounted) return;
      Navigator.pop(context);
      setState(() {
        showError = true;
        _errorMessage = 'Incorrect OTP, please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => Navigator.pop(context),
              child: Padding(
                padding: const EdgeInsets.only(left: 18.0, top: 40),
                child: Container(
                  height: 40,
                  width: 40,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(Radius.circular(13)),
                    border:
                        Border.all(color: AppColors.lightBlueGray, width: 1),
                  ),
                  child: const Center(
                    child: Padding(
                      padding: EdgeInsets.only(left: 8.0),
                      child: Icon(Icons.arrow_back_ios_new_rounded,
                          color: AppColors.black),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 20, left: 26.0, right: 8),
              child: Text(
                textScaleFactor: 1.0,
                AppKeys.otpVerification.tr(context),
                style: AppTextStyles.poppins70024
                    .copyWith(color: AppColors.darkBlueGray),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 20, left: 26.0, right: 8),
              child: Text(
                textScaleFactor: 1.0,
                AppKeys.enterVerificationCode.tr(context),
                style: AppTextStyles.poppins50014
                    .copyWith(color: AppColors.coolGray),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                  left: 26.0, right: 26, top: 26, bottom: 20),
              child: TextField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style:
                    AppTextStyles.poppins40020.copyWith(color: AppColors.black),
                decoration: const InputDecoration(
                  counterText: "", // Hide counter
                  border: UnderlineInputBorder(),
                  hintText: "Enter OTP",
                ),
                autofillHints: const [], // Prevent autofill
                onChanged: (value) {
                  setState(() {
                    _otpCode = value;
                    if (showError) {
                      showError = false;
                    }
                  });
                },
              ),
            ),
            if (showError)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 26.0),
                  child: Text(
                    textScaleFactor: 1.0,
                    _errorMessage,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.poppins40014
                        .copyWith(color: AppColors.red),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(26.0),
              child: CustomTextButton(
                text: AppKeys.verify.tr(context),
                onPressed: _verifyOtp,
                textColor: AppColors.white,
              ),
            ),
            const SizedBox(height: 225),
            Align(
              alignment: Alignment.bottomCenter,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 10, left: 26.0),
                    child: Text(
                      textScaleFactor: 1.0,
                      AppKeys.didntReceiveCode.tr(context),
                      style: AppTextStyles.poppins50014
                          .copyWith(color: AppColors.darkBlueGray),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 10, left: 8, right: 26),
                    child: InkWell(
                      onTap: isCountingDown ? null : () => submit(context),
                      child: Text(
                        isCountingDown
                            ? '$countdown seconds'
                            : AppKeys.resend.tr(context),
                        textScaleFactor: 1.0,
                        style: AppTextStyles.poppins70015
                            .copyWith(color: AppColors.darkBlueGray),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
