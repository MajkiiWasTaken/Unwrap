import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import 'wish_editor.dart';
import 'wish_photo.dart';

class WishPanel extends StatefulWidget {
  const WishPanel({super.key, required this.account});
  final AuthSession account;

  @override
  State<WishPanel> createState() => _WishPanelState();
}

class _WishPanelState extends State<WishPanel> {
  List<dynamic> _wishes = [];
  List<dynamic> _families = [];
  String? _user;
  int _revision = 0;
  bool _busy = false;
  bool _failed = false;
  bool _mine = true;
  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${widget.account.token}',
    'Content-Type': 'application/json',
  };
  Uri _uri(String path) => Uri.parse('$apiBase/api/v1/$path');

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Refresh only the data the current account is authorized to see.
  Future<void> _load() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final responses = await Future.wait([
        http.get(_uri('wishes'), headers: _headers),
        http.get(_uri('families'), headers: _headers),
      ]).timeout(const Duration(seconds: 10));
      if (responses.any((r) => r.statusCode != 200))
        throw StateError('request');
      final data = jsonDecode(responses[0].body) as Map<String, dynamic>;
      if (mounted)
        setState(() {
          _revision++;
          _user = data['user_id'] as String;
          _wishes = data['wishes'] as List<dynamic>;
          _families = jsonDecode(responses[1].body) as List<dynamic>;
        });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Reload after each successful mutation so the server remains the source of truth.
  Future<void> _mutate(
    String method,
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final request = http.Request(method, _uri(path))
        ..headers.addAll(_headers);
      if (data != null) request.body = jsonEncode(data);
      final response = await request.send().timeout(
        const Duration(seconds: 30),
      );
      await response.stream.drain<void>().timeout(const Duration(seconds: 10));
      if (response.statusCode != 201 && response.statusCode != 204)
        throw StateError('request');
      if (mounted) await _load();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? wish]) async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => WishEditor(
          wish: wish,
          families: _families,
          user: _user!,
          headers: _headers,
        ),
      ),
    );
    if (!mounted || result == null) return;
    await _mutate(
      wish == null ? 'POST' : 'PUT',
      wish == null ? 'wishes' : 'wishes/${wish['id']}',
      result,
    );
  }

  Future<void> _remove(String id) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.removeWish),
        content: Text(l.wishDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.removeWish),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _mutate('DELETE', 'wishes/$id');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final visible = _wishes.where((w) {
      final mine = (w['recipients'] as List).any((r) => r['id'] == _user);
      return mine == _mine;
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l.wishes, style: theme.textTheme.headlineMedium),
            ),
            IconButton(
              onPressed: _busy ? null : _load,
              tooltip: l.authRetry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: true, label: Text(l.myWishes)),
            ButtonSegment(value: false, label: Text(l.familyWishes)),
          ],
          selected: {_mine},
          onSelectionChanged: (v) => setState(() => _mine = v.first),
        ),
        const SizedBox(height: 24),
        if (_busy) const LinearProgressIndicator(),
        if (_failed)
          Text(
            l.authServerError,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (!_busy && !_failed && visible.isEmpty) Text(l.noWishes),
        for (final raw in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _card(raw as Map<String, dynamic>),
          ),
        if (_mine)
          FilledButton.icon(
            onPressed: _busy || _user == null ? null : () => _edit(),
            icon: const Icon(Icons.add),
            label: Text(l.addWish),
          ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> w) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final recipients = w['recipients'] as List;
    final names = recipients
        .map(
          (r) =>
              '${r['display_name']}${r['accepted'] == true ? '' : ' (${l.wishPending})'}',
        )
        .join(', ');
    final families = _families.where((f) => f['id'] == w['family_id']);
    final price = w['price_minor'] as num?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.card_giftcard_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    w['title'] as String,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (w['can_edit'] == true) ...[
                  IconButton(
                    onPressed: _busy ? null : () => _edit(w),
                    tooltip: l.wishEdit,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    onPressed: _busy ? null : () => _remove(w['id'] as String),
                    tooltip: l.removeWish,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ],
            ),
            if (w['has_photo'] == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ServerPhoto(
                      key: ValueKey('${w['id']}:$_revision'),
                      id: w['id'] as String,
                      headers: _headers,
                    ),
                  ),
                ),
              ),
            if (price != null)
              Text(
                NumberFormat.simpleCurrency(
                  locale: l.localeName,
                  name: w['currency'] as String,
                ).format(price / 100),
              ),
            const SizedBox(height: 8),
            Text(
              families.isEmpty
                  ? l.wishPrivate
                  : families.first['name'] as String,
            ),
            Text(names),
            if ((w['note'] as String).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(w['note'] as String),
              ),
            for (final entry in {'product_url': l.wishLink}.entries)
              if ((w[entry.key] as String).isNotEmpty)
                TextButton.icon(
                  onPressed: () => Clipboard.setData(
                    ClipboardData(text: w[entry.key] as String),
                  ),
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text('${l.familyCopy}: ${entry.value}'),
                ),
            if ((w['image_url'] as String).startsWith('https://'))
              TextButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(l.wishImage),
                    content: SizedBox(
                      width: 300,
                      height: 240,
                      child: Image.network(
                        w['image_url'] as String,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            Center(child: Text(l.authServerError)),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(l.cancel),
                      ),
                    ],
                  ),
                ),
                icon: const Icon(Icons.image_outlined),
                label: Text(l.wishPreviewImage),
              ),
            if (w['pending_for_me'] == true) ...[
              const SizedBox(height: 12),
              Text(l.wishInvitation),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _mutate('POST', 'wishes/${w['id']}/decision', {
                            'accept': true,
                          }),
                    child: Text(l.wishAccept),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _mutate('POST', 'wishes/${w['id']}/decision', {
                            'accept': false,
                          }),
                    child: Text(l.wishDecline),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
