import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_member.dart';
import '../wishes/wish_panel.dart';
import 'event_models.dart';

class FamilyEventsScreen extends StatefulWidget {
  const FamilyEventsScreen({
    super.key,
    required this.account,
    required this.family,
  });

  final AuthSession account;
  final FamilyGroup family;

  @override
  State<FamilyEventsScreen> createState() => _FamilyEventsScreenState();
}

class _FamilyEventsScreenState extends State<FamilyEventsScreen> {
  late FamilyGroup _family = widget.family;
  bool _busy = false;
  bool _failed = false;
  bool _available = true;

  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${widget.account.token}',
    'Content-Type': 'application/json',
  };

  bool get _signedIn => authSession.value?.token == widget.account.token;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_signedIn) return;

    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final response = await http
          .get(Uri.parse('$apiBase/api/v1/families'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw StateError('Family unavailable');

      final families = (jsonDecode(response.body) as List)
          .map((item) => FamilyGroup.fromJson(item as Map<String, dynamic>))
          .where((family) => family.id == widget.family.id);
      if (mounted && _signedIn) {
        setState(() {
          _available = families.isNotEmpty;
          if (_available) _family = families.first;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mutate(
    String method, {
    String? id,
    Map<String, dynamic>? data,
  }) async {
    if (_busy || !_signedIn) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final suffix = id == null ? '' : '/$id';
      final request = http.Request(
        method,
        Uri.parse('$apiBase/api/v1/families/${widget.family.id}/events$suffix'),
      )..headers.addAll(_headers);
      if (data != null) request.body = jsonEncode(data);
      final response = await request.send().timeout(
        const Duration(seconds: 10),
      );
      await response.stream.drain<void>().timeout(const Duration(seconds: 10));
      if (response.statusCode != 201 && response.statusCode != 204) {
        throw StateError('Event update failed');
      }
      if (mounted) await _load();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([FamilyEvent? event]) async {
    final l10n = AppLocalizations.of(context)!;
    final form = GlobalKey<FormState>();
    var title = event?.title ?? '';
    var date = event?.date ?? DateTime.now();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(event == null ? l10n.eventCreate : l10n.eventEdit),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  maxLength: 100,
                  onChanged: (value) => title = value,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? l10n.wishInvalid
                      : null,
                  decoration: InputDecoration(labelText: l10n.eventName),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2199, 12, 31),
                    );
                    if (selected != null && context.mounted) {
                      update(() => date = selected);
                    }
                  },
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(DateFormat.yMMMd(l10n.localeName).format(date)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, {
                    'title': title.trim(),
                    'event_date': dateKey(date),
                  });
                }
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      await _mutate(
        event == null ? 'POST' : 'PUT',
        id: event?.id,
        data: result,
      );
    }
  }

  Future<void> _remove(FamilyEvent event) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.eventDelete),
        content: Text(l10n.eventDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.eventDelete),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await _mutate('DELETE', id: event.id);
    }
  }

  void _open(FamilyEvent event) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EventWishesScreen(
          account: widget.account,
          family: _family,
          event: event,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<AuthSession?>(
      valueListenable: authSession,
      builder: (context, session, _) => Scaffold(
        appBar: AppBar(
          title: Text(l10n.events),
          actions: [
            IconButton(
              onPressed: !_signedIn || _busy ? null : _load,
              tooltip: l10n.authRetry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: !_signedIn || !_available
            ? Center(child: Text(l10n.familyAccountRequired))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        _family.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      if (_busy) const LinearProgressIndicator(),
                      if (_failed) Text(l10n.authServerError),
                      if (!_busy && _family.events.isEmpty)
                        Text(l10n.eventEmpty),
                      for (final event in _family.events)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: ListTile(
                              leading: const Icon(Icons.event_outlined),
                              title: Text(event.title),
                              subtitle: Text(
                                DateFormat.yMMMd(
                                  l10n.localeName,
                                ).format(event.date),
                              ),
                              onTap: _busy ? null : () => _open(event),
                              trailing: event.canEdit
                                  ? PopupMenuButton<String>(
                                      enabled: !_busy,
                                      onSelected: (action) {
                                        if (action == 'edit') {
                                          _edit(event);
                                        } else {
                                          _remove(event);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text(l10n.eventEdit),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text(l10n.eventDelete),
                                        ),
                                      ],
                                    )
                                  : const Icon(Icons.chevron_right),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _edit(),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.eventCreate),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class EventWishesScreen extends StatelessWidget {
  const EventWishesScreen({
    super.key,
    required this.account,
    required this.family,
    required this.event,
  });

  final AuthSession account;
  final FamilyGroup family;
  final FamilyEvent event;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(event.title)),
      body: ValueListenableBuilder<AuthSession?>(
        valueListenable: authSession,
        builder: (context, session, _) {
          if (session?.token != account.token) {
            return Center(child: Text(l10n.familyAccountRequired));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(DateFormat.yMMMd(l10n.localeName).format(event.date)),
                  const SizedBox(height: 16),
                  WishPanel(
                    account: account,
                    eventId: event.id,
                    eventFamilyId: family.id,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
