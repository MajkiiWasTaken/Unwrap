import 'package:flutter/material.dart';

import '../../core/settings/settings_controller.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../catalog/catalog_panel.dart';
import '../family/family_panel.dart';
import '../wishes/wish_panel.dart';
import '../profile/profile_panel.dart';
import '../notifications/notification_bell.dart';
import 'home_dashboard.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.settings});
  final SettingsController settings;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  WishFilter _wishFilter = WishFilter.mine;
  String _catalogQuery = '';
  int _catalogRequest = 0;

  void _openCatalog(String query) {
    setState(() {
      _catalogQuery = query;
      _catalogRequest++;
      _index = 2;
    });
  }

  void _openWishes(WishFilter filter) {
    setState(() {
      _wishFilter = filter;
      _index = 1;
    });
  }

  Future<void> _addWish() async {
    if (authSession.value != null) {
      _openWishes(WishFilter.mine);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    String draft = '';
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.addWish),
        content: TextField(
          autofocus: true,
          onChanged: (value) => draft = value,
          decoration: InputDecoration(labelText: l10n.wishName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft.trim()),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (value != null && value.isNotEmpty) await widget.settings.addWish(value);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AuthSession?>(
    valueListenable: authSession,
    builder: (context, account, _) => _build(context, account),
  );
  Widget _build(BuildContext context, AuthSession? account) {
    final l10n = AppLocalizations.of(context)!;
    final settings = widget.settings;
    final theme = Theme.of(context);
    final labels = [
      l10n.home,
      l10n.wishes,
      l10n.explore,
      l10n.family,
      l10n.profile,
    ];
    final icons = [
      Icons.home_outlined,
      Icons.favorite_border,
      Icons.search,
      Icons.people_outline,
      Icons.person_outline,
    ];
    final wishes = settings.wishes;
    final pages = <Widget>[
      HomeDashboard(
        account: account,
        localWishCount: wishes.length,
        onWishes: _openWishes,
        onFamily: () => setState(() => _index = 3),
        onProfile: () => setState(() => _index = 4),
        onSearch: _openCatalog,
      ),
      if (account != null)
        WishPanel(
          key: ValueKey((account.token, _wishFilter)),
          account: account,
          initialFilter: _wishFilter,
        )
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.myWishes, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            if (wishes.isEmpty) Text(l10n.noWishes),
            for (var i = 0; i < wishes.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.card_giftcard),
                    title: Text(wishes[i]),
                    trailing: IconButton(
                      tooltip: l10n.removeWish,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => settings.removeWish(i),
                    ),
                  ),
                ),
              ),
          ],
        ),
      CatalogPanel(key: ValueKey(_catalogRequest), initialQuery: _catalogQuery),
      const FamilyPanel(),
      ProfilePanel(settings: settings),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'unwrap.',
          style: TextStyle(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        actions: [
          if (account != null)
            NotificationBell(key: ValueKey(account.token), account: account),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            // Each tab gets its own scroll position. Returning home starts at the top.
            child: _index == 2
                ? pages[_index]
                : ListView(
                    key: ValueKey(_index),
                    primary: false,
                    padding: _index == 0
                        ? const EdgeInsets.fromLTRB(16, 8, 16, 88)
                        : const EdgeInsets.all(20),
                    children: [pages[_index]],
                  ),
          ),
        ),
      ),
      floatingActionButton: (_index == 0 || (_index == 1 && account == null))
          ? FloatingActionButton.small(
              onPressed: _addWish,
              tooltip: l10n.addWish,
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        height: 64,
        labelBehavior: MediaQuery.sizeOf(context).width < 380
            ? NavigationDestinationLabelBehavior.onlyShowSelected
            : NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) {
          if (index == 2 && _index != 2) {
            _openCatalog('');
          } else {
            setState(() => _index = index);
          }
        },
        destinations: [
          for (var i = 0; i < labels.length; i++)
            NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
        ],
      ),
    );
  }
}
