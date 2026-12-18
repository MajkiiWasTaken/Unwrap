import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import 'notification_api.dart';
import 'notification_screen.dart';

/// Refresh only while the app is in the foreground. Each account owns its
/// notification badge and any in-flight results from another account are ignored.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key, required this.account, this.api});

  final AuthSession account;
  final NotificationApi? api;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell>
    with WidgetsBindingObserver {
  late final _api = widget.api ?? NotificationApi();
  Timer? _timer;
  int _unread = 0;
  bool _loading = false;
  bool _refreshAgain = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (!_foreground) return;
    unawaited(_refresh());
    _timer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(_refresh()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _start();
  }

  Future<void> _refresh() async {
    if (!_foreground) return;
    if (_loading) {
      _refreshAgain = true;
      return;
    }
    _loading = true;
    final account = widget.account;
    try {
      final inbox = await _api.inbox(account);
      if (mounted &&
          authSession.value?.token == account.token &&
          widget.account.token == account.token) {
        setState(() => _unread = inbox.unreadCount);
      }
    } catch (_) {
      // Keep the previous badge on temporary network errors.
    } finally {
      _loading = false;
      if (mounted && _refreshAgain) {
        _refreshAgain = false;
        unawaited(_refresh());
      }
    }
  }

  Future<void> _open() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NotificationScreen(account: widget.account, api: _api),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: AppLocalizations.of(context)!.notifications,
      onPressed: _open,
      icon: Badge(
        isLabelVisible: _unread > 0,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
