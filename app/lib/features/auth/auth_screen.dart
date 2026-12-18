import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../l10n/app_localizations.dart';
import 'auth_session.dart';
import 'email_recovery_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.register});
  final bool register;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.register && _password.text.runes.length < 6) {
      setState(() => _error = 'passwordLength');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await http
          .post(
            Uri.parse(
              '$apiBase/api/v1/auth/${widget.register ? 'register' : 'login'}',
            ),
            headers: {
              'Content-Type': 'application/json',
              if (kIsWeb) 'X-Unwrap-Web': '1',
            },
            body: jsonEncode({
              'email': _email.text.trim(),
              'password': _password.text,
              if (widget.register) 'display_name': _name.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final user = data['user'] as Map<String, dynamic>;
        final account = AuthSession.fromUser(data['token'] as String, user);
        await saveSession(account);
        if (!mounted) return;

        if (widget.register && !account.emailVerified) {
          await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => EmailRecoveryScreen.verify(account: account),
            ),
          );
          if (!mounted) return;
        }
        Navigator.pop(context, true);
        return;
      }
      setState(
        () => _error = switch (response.statusCode) {
          400 || 422 => 'input',
          401 => 'credentials',
          409 => 'exists',
          429 => 'rate',
          _ => 'server',
        },
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'server');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EmailRecoveryScreen.reset(initialEmail: _email.text),
      ),
    );
    if (!mounted || changed != true) return;

    _password.clear();
    setState(() => _error = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.recoveryPasswordChanged),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final error = switch (_error) {
      'passwordLength' => l.authPasswordHint,
      'input' => l.authInvalidInput,
      'credentials' => l.authInvalidCredentials,
      'exists' => l.authEmailExists,
      'rate' => l.authRateLimit,
      'server' => l.authServerError,
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  widget.register ? l.authRegister : l.signIn,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.register
                      ? l.authRegisterSubtitle
                      : l.authLoginSubtitle,
                ),
                const SizedBox(height: 32),
                if (widget.register) ...[
                  TextField(
                    controller: _name,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: l.authName),
                  ),
                  const SizedBox(height: 20),
                ],
                TextField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l.authEmail),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: _hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: l.authPassword,
                    helperText: widget.register ? l.authPasswordHint : null,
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
                if (!widget.register)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: Text(l.recoveryForgotPassword),
                    ),
                  ),
                if (error != null) ...[
                  const SizedBox(height: 16),
                  Text(error, style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(widget.register ? l.authRegister : l.signIn),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
