import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_member.dart';
import 'reservation_controls.dart';
import 'wish_editor.dart';
import 'wish_photo.dart';
import 'wish_list_filters.dart';

enum WishFilter { mine, family, reservations }

class WishPanel extends StatefulWidget {
  const WishPanel({
    super.key,
    required this.account,
    this.initialFilter = WishFilter.mine,
    this.memberId,
    this.memberFamilyId,
    this.eventId,
    this.eventFamilyId,
    this.focusedWishId,
  });

  final AuthSession account;
  final WishFilter initialFilter;
  final String? memberId;
  final String? memberFamilyId;
  final String? eventId;
  final String? eventFamilyId;
  final String? focusedWishId;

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
  late WishFilter _filter;
  final _search = TextEditingController();
  WishSort _sort = WishSort.newest;
  String? _occasion;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${widget.account.token}',
    'Content-Type': 'application/json',
  };
  Uri _uri(String path) => Uri.parse('$apiBase/api/v1/$path');

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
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
      if (response.statusCode == 409 && path.endsWith('/reservation')) {
        // Another buyer may have reserved the gift since the last refresh.
        if (mounted) {
          await _load();
          if (mounted) {
            final l10n = AppLocalizations.of(context)!;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l10n.reservationConflict)));
          }
        }
        return;
      }

      if (response.statusCode != 201 && response.statusCode != 204) {
        throw StateError('request');
      }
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
          draft: wish == null && widget.eventId != null
              ? {'family_id': widget.eventFamilyId, 'event_id': widget.eventId}
              : null,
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

  Future<void> _reservationAction(String id, ReservationAction action) async {
    final path = 'wishes/$id/reservation';

    switch (action) {
      case ReservationAction.reserve:
        await _mutate('POST', path);
        break;
      case ReservationAction.purchase:
        await _mutate('PUT', path, {'purchased': true});
        break;
      case ReservationAction.undoPurchase:
        await _mutate('PUT', path, {'purchased': false});
        break;
      case ReservationAction.cancel:
        final l10n = AppLocalizations.of(context)!;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l10n.reservationCancel),
            content: Text(l10n.reservationCancelConfirm),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.reservationCancel),
              ),
            ],
          ),
        );

        if (mounted && confirmed == true) {
          await _mutate('DELETE', path);
        }
        break;
    }
  }

  bool _matchesFilter(dynamic wish) {
    if (widget.focusedWishId != null) {
      return wish['id'] == widget.focusedWishId;
    }

    if (widget.eventId != null) {
      return wish['event_id'] == widget.eventId &&
          wish['family_id'] == widget.eventFamilyId;
    }

    final memberId = widget.memberId;
    final familyId = widget.memberFamilyId;
    if (memberId != null && familyId != null) {
      final isFamilyMember = _families.any(
        (family) =>
            family['id'] == familyId &&
            (family['members'] as List).any(
              (member) => member['id'] == memberId,
            ),
      );
      if (!isFamilyMember) return false;
      return isMemberWish(
        wish as Map<String, dynamic>,
        memberId: memberId,
        familyId: familyId,
      );
    }

    final recipients = wish['recipients'] as List;
    final isRecipient = recipients.any((recipient) => recipient['id'] == _user);
    final isOwnWish = wish['creator_id'] == _user || isRecipient;

    switch (_filter) {
      case WishFilter.mine:
        return isOwnWish;
      case WishFilter.family:
        return !isOwnWish;
      case WishFilter.reservations:
        return wish['reservation']?['is_mine'] == true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final matching = _wishes
        .where(_matchesFilter)
        .cast<Map<String, dynamic>>()
        .toList();
    final occasions = <String, String>{};
    for (final family in _families) {
      for (final event in family['events'] as List? ?? []) {
        if (matching.any((wish) => wish['event_id'] == event['id'])) {
          occasions[event['id'] as String] = event['title'] as String;
        }
      }
    }
    final selectedOccasion = _occasion == '' || occasions.containsKey(_occasion)
        ? _occasion
        : null;
    final visible = widget.focusedWishId != null
        ? matching
        : filterWishes(
            matching,
            query: _search.text,
            sort: _sort,
            occasion: selectedOccasion,
          );
    final isMemberView = widget.memberId != null;
    final isEventView = widget.eventId != null;
    final isFocused = widget.focusedWishId != null;
    final eventAvailable =
        !isEventView ||
        _families.any(
          (family) =>
              family['id'] == widget.eventFamilyId &&
              (family['events'] as List? ?? []).any(
                (event) => event['id'] == widget.eventId,
              ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isMemberView ? l.memberViewWishes : l.wishes,
                style: isMemberView
                    ? theme.textTheme.titleLarge
                    : theme.textTheme.headlineMedium,
              ),
            ),
            IconButton(
              onPressed: _busy ? null : _load,
              tooltip: l.authRetry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!isMemberView && !isEventView && !isFocused)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in {
                WishFilter.mine: l.myWishes,
                WishFilter.family: l.familyWishes,
                WishFilter.reservations: l.myReservations,
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _filter == entry.key,
                  onSelected: (_) => setState(() {
                    _filter = entry.key;
                    _occasion = null;
                  }),
                ),
            ],
          ),
        if (!isFocused && matching.isNotEmpty) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: l.wishSearch,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l.catalogClear,
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<WishSort>(
                value: _sort,
                onChanged: (value) {
                  if (value != null) setState(() => _sort = value);
                },
                items: [
                  for (final entry in {
                    WishSort.newest: l.wishSortNewest,
                    WishSort.oldest: l.wishSortOldest,
                    WishSort.title: l.wishSortName,
                    WishSort.priceAscending: l.wishSortPriceLow,
                    WishSort.priceDescending: l.wishSortPriceHigh,
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
              ),
              if (!isEventView && occasions.isNotEmpty)
                DropdownButton<String>(
                  value: selectedOccasion ?? 'all',
                  onChanged: (value) => setState(() {
                    _occasion = value == 'all' ? null : value;
                  }),
                  items: [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(l.wishAllOccasions),
                    ),
                    DropdownMenuItem(value: '', child: Text(l.eventNone)),
                    for (final entry in occasions.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            entry.value,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          if (_sort == WishSort.priceAscending ||
              _sort == WishSort.priceDescending)
            Text(l.wishSortPriceHint, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 16),
        if (_busy) const LinearProgressIndicator(),
        if (_failed)
          Text(
            l.authServerError,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (!_busy && !_failed && visible.isEmpty)
          Text(
            matching.isNotEmpty
                ? l.wishNoFilterResults
                : _filter == WishFilter.reservations
                ? l.reservationEmpty
                : l.noWishes,
          ),
        for (final raw in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _card(raw as Map<String, dynamic>),
          ),
        if (!isMemberView &&
            !isFocused &&
            (isEventView || _filter == WishFilter.mine))
          FilledButton.icon(
            onPressed: _busy || _user == null || !eventAvailable
                ? null
                : () => _edit(),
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
    final events = families.isEmpty
        ? <dynamic>[]
        : (families.first['events'] as List? ?? []);
    final event = events.where((item) => item['id'] == w['event_id']);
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
              w['public_shared'] == true
                  ? l.wishPublic
                  : families.isEmpty
                  ? l.wishPrivate
                  : families.first['name'] as String,
            ),
            Text(names),
            if (event.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${l.eventOccasion}: ${event.first['title']}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if ((w['note'] as String).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(w['note'] as String),
              ),
            if ((w['product_url'] as String).isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  final url = w['product_url'] as String;
                  final uri = Uri.tryParse(url);
                  try {
                    if (uri == null ||
                        !['http', 'https'].contains(uri.scheme) ||
                        !await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        )) {
                      throw StateError('Could not open product URL');
                    }
                  } catch (_) {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(l.liveLinkCopied)));
                    }
                  }
                },
                icon: const Icon(Icons.open_in_new),
                label: Text(l.liveOpenLink),
              ),
            if (w['has_photo'] != true &&
                isCatalogImage(w['image_url'] as String))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 180,
                  child: CatalogPhoto(url: w['image_url'] as String),
                ),
              ),
            if (!isCatalogImage(w['image_url'] as String) &&
                (w['image_url'] as String).startsWith('https://'))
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
            if (w['reservation'] is Map<String, dynamic>)
              ReservationControls(
                reservation: w['reservation'] as Map<String, dynamic>,
                busy: _busy,
                onAction: (action) =>
                    _reservationAction(w['id'] as String, action),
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
