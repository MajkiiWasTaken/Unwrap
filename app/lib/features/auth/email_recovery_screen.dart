import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import 'auth_session.dart';
import 'email_recovery_api.dart';

/// Two-step verification and password recovery. A code is sent only after
/// the user requests it. Passwords and codes are never persisted locally.
class EmailRecoveryScreen extends StatefulWidget {
  const EmailRecoveryScreen.verify({super.key, required AuthSession account})
    : account = account,
      initialEmail = '';

  const EmailRecoveryScreen.reset({super.key, this.initialEmail = ''})
    : account = null;

  final AuthSession? account;
  final String initialEmail;

  @override
  State<EmailRecoveryScreen> createState() => _EmailRecoveryScreenState();
}

class _EmailRecoveryScreenState extends State<EmailRecoveryScreen> {
  final _api = EmailRecoveryApi();
  late final _email = TextEditingController(
    text: widget.account?.email ?? widget.initialEmail,
  );
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _requested = false;
  bool _busy = false;
  bool _hidden = true;
  String? _error;
  Timer? _timer;
  DateTime? _resendAt;
  int _remaining = 0;

  bool get _verify => widget.account != null;
  bool get _active =>
      !_verify || authSession.value?.token == widget.account!.token;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    _resendAt = DateTime.now().add(const Duration(minutes: 1));
    _remaining = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final seconds = _resendAt!.difference(DateTime.now()).inSeconds + 1;
      setState(() => _remaining = seconds.clamp(0, 60).toInt());
      if (_remaining == 0) timer.cancel();
    });
  }

  String _message(Object error, AppLocalizations l10n) {
    if (error is EmailRecoveryException) {
      return switch (error.status) {
        400 => l10n.recoveryInvalidCode,
        401 => l10n.authInvalidCredentials,
        429 => l10n.authRateLimit,
        503 => l10n.recoveryMailUnavailable,
        _ => l10n.authServerError,
      };
    }
    return l10n.authServerError;
  }

  Future<void> _request() async {
    if (_busy || !_active || _remaining > 0) return;
    final l10n = AppLocalizations.of(context)!;
    final email = _email.text.trim();
    if (!_verify &&
        (email.isEmpty || !email.contains('@') || email.length > 254)) {
      setState(() => _error = l10n.authInvalidInput);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final language = l10n.localeName.startsWith('cs') ? 'cs' : 'en';
      if (_verify) {
        final alreadyVerified = await _api.requestVerification(
          widget.account!,
          language,
        );
        if (alreadyVerified) {
          _markVerified();
          if (mounted && _active) Navigator.pop(context, true);
          return;
        }
      } else {
        await _api.requestReset(email, language);
      }
      if (!mounted || !_active) return;
      setState(() {
        _requested = true;
        _code.clear();
        _startCooldown();
      });
    } catch (error) {
      if (mounted) setState(() => _error = _message(error, l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _markVerified() {
    final current = authSession.value;
    if (current != null && current.token == widget.account?.token) {
      authSession.value = current.withVerifiedEmail();
    }
  }

  Future<void> _submit() async {
    if (_busy || !_active) return;
    final l10n = AppLocalizations.of(context)!;
    final code = _code.text.trim();
    if (!validRecoveryCode(code)) {
      setState(() => _error = l10n.recoveryCodeFormat);
      return;
    }
    if (!_verify && !validRecoveryPassword(_password.text)) {
      setState(() => _error = l10n.authPasswordHint);
      return;
    }
    if (!_verify && _password.text != _confirm.text) {
      setState(() => _error = l10n.recoveryPasswordMismatch);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_verify) {
        await _api.confirmVerification(widget.account!, code);
        _markVerified();
      } else {
        await _api.resetPassword(_email.text.trim(), code, _password.text);
      }
      if (!mounted || !_active) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error, l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Text(
                  _verify ? l10n.recoveryVerifyEmail : l10n.recoveryResetTitle,
                  style: theme.textTheme.headlineLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  _verify ? l10n.recoveryVerifyHint : l10n.recoveryResetHint,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _email,
                  enabled: !_verify && !_requested && !_busy,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(labelText: l10n.authEmail),
                ),
                if (_requested) ...[
                  const SizedBox(height: 16),
                  Text(
                    _verify
                        ? l10n.recoveryVerificationRequested
                        : l10n.recoveryResetRequested,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _code,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 8,
                    decoration: InputDecoration(
                      labelText: l10n.recoveryCode,
                      hintText: '12345678',
                    ),
                  ),
                  if (!_verify) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: _hidden,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: l10n.recoveryNewPassword,
                        helperText: l10n.authPasswordHint,
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _hidden = !_hidden),
                          icon: Icon(
                            _hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _confirm,
                      enabled: !_busy,
                      obscureText: _hidden,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: l10n.recoveryConfirmPassword,
                      ),
                    ),
                  ],
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed:
                      _busy || !_active || (!_requested && _remaining > 0)
                      ? null
                      : (_requested ? _submit : _request),
                  child: Text(
                    _requested
                        ? (_verify
                              ? l10n.recoveryVerifyEmail
                              : l10n.recoveryResetTitle)
                        : _remaining > 0
                        ? '${l10n.recoverySendCode} ($_remaining s)'
                        : l10n.recoverySendCode,
                  ),
                ),
                if (_requested) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy || _remaining > 0 ? null : _request,
                    child: Text(
                      _remaining > 0
                          ? '${l10n.recoveryResend} ($_remaining s)'
                          : l10n.recoveryResend,
                    ),
                  ),
                  if (!_verify)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              setState(() {
                                _requested = false;
                                _code.clear();
                                _password.clear();
                                _confirm.clear();
                                _error = null;
                                // Keep the remaining cooldown for the current screen.
                              });
                            },
                      child: Text(l10n.recoveryChangeEmail),
                    ),
                ],
                if (_verify)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.pop(context, false),
                    child: Text(l10n.maybeLater),
                  ),
                if (_busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
