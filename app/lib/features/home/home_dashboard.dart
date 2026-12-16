import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_member.dart';
import '../events/upcoming_events.dart';
import 'family_preview.dart';
import '../profile/profile_avatar.dart';
import '../wishes/wish_panel.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.wishes,
    required this.families,
    required this.reservations,
    required this.pending,
    required this.recent,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    return DashboardSummary(
      wishes: json['wish_count'] as int,
      families: json['family_count'] as int,
      reservations: json['reserved_count'] as int,
      pending: json['pending_count'] as int,
      recent: List<String>.from(json['recent_titles'] as List),
    );
  }

  final int wishes;
  final int families;
  final int reservations;
  final int pending;
  final List<String> recent;
}

class HomeDashboard extends StatefulWidget {
  const HomeDashboard({
    super.key,
    required this.account,
    required this.localWishCount,
    required this.onWishes,
    required this.onFamily,
    required this.onProfile,
    required this.onSearch,
  });

  final AuthSession? account;
  final int localWishCount;
  final ValueChanged<WishFilter> onWishes;
  final VoidCallback onFamily;
  final VoidCallback onProfile;
  final ValueChanged<String> onSearch;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  final _search = TextEditingController();
  DashboardSummary? _summary;
  List<FamilyGroup>? _families;
  bool _familyFailed = false;
  bool _loading = false;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HomeDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account?.token != widget.account?.token) {
      _request++;
      _loading = false;
      _summary = null;
      _families = null;
      _familyFailed = false;
      _failed = false;
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final account = widget.account;
    if (account == null || _loading) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
      _familyFailed = false;
    });

    // Fetch family profiles and statistics concurrently. Either may fail independently.
    final familyRequest = _loadFamilies(account, request);
    try {
      final response = await http
          .get(
            Uri.parse('$apiBase/api/v1/dashboard'),
            headers: {'Authorization': 'Bearer ${account.token}'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw StateError('Dashboard unavailable');
      final summary = DashboardSummary.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
      if (mounted &&
          request == _request &&
          authSession.value?.token == account.token) {
        setState(() => _summary = summary);
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _failed = true);
      }
    } finally {
      await familyRequest;
      if (mounted && request == _request) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadFamilies(AuthSession account, int request) async {
    try {
      final response = await http
          .get(
            Uri.parse('$apiBase/api/v1/families'),
            headers: {'Authorization': 'Bearer ${account.token}'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw StateError('Family profiles unavailable');
      }

      final families = (jsonDecode(response.body) as List)
          .map((family) => FamilyGroup.fromJson(family as Map<String, dynamic>))
          .toList();

      if (mounted && request == _request) {
        setState(() => _families = families);
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _familyFailed = true);
      }
    }
  }

  Widget _tile({
    required String label,
    required IconData icon,
    required int? count,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count?.toString() ?? '—',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(label, style: theme.textTheme.labelSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final account = widget.account;
    final summary = _summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                account == null
                    ? l10n.welcome
                    : '${l10n.dashboardGreeting}, ${account.name}',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (account != null)
              InkWell(
                onTap: widget.onProfile,
                borderRadius: BorderRadius.circular(32),
                child: ProfileAvatar(
                  name: account.name,
                  token: account.token,
                  userId: account.userId,
                  version: account.avatarVersion,
                  size: 44,
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (account != null) ...[
          if (_families != null)
            FamilyPreview(
              key: ValueKey(account.token),
              account: account,
              families: _families!,
              onManage: widget.onFamily,
              onMemberClosed: _load,
            )
          else if (!_familyFailed)
            const LinearProgressIndicator(),
          if (_familyFailed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.authServerError),
              trailing: IconButton(
                tooltip: l10n.authRetry,
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ),
          const SizedBox(height: 18),
        ],
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (query) => widget.onSearch(query.trim()),
          decoration: InputDecoration(
            hintText: l10n.catalogSearch,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: l10n.liveSearch,
              onPressed: () => widget.onSearch(_search.text.trim()),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        if (account != null && _families != null && _families!.isNotEmpty) ...[
          const SizedBox(height: 18),
          UpcomingEvents(
            account: account,
            families: _families!,
            onClosed: _load,
            onManage: widget.onFamily,
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.dashboardOverview,
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (account != null)
              IconButton(
                tooltip: l10n.authRetry,
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_failed)
          Text(
            l10n.authServerError,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _tile(
                label: l10n.myWishes,
                icon: Icons.favorite_border,
                count: account == null
                    ? widget.localWishCount
                    : summary?.wishes,
                onTap: () => widget.onWishes(WishFilter.mine),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _tile(
                label: l10n.myFamily,
                icon: Icons.people_outline,
                count: summary?.families,
                onTap: widget.onFamily,
              ),
            ),
          ],
        ),
        if (account != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _tile(
                  label: l10n.myReservations,
                  icon: Icons.card_giftcard_outlined,
                  count: summary?.reservations,
                  onTap: () => widget.onWishes(WishFilter.reservations),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _tile(
                  label: l10n.dashboardPending,
                  icon: Icons.mail_outline,
                  count: summary?.pending,
                  onTap: () => widget.onWishes(WishFilter.mine),
                ),
              ),
            ],
          ),
        ],
        if (summary != null && summary.recent.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(l10n.dashboardRecent, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final title in summary.recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.favorite_border, size: 20),
                  title: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => widget.onWishes(WishFilter.mine),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
