import 'package:flutter/material.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../family/family_panel.dart';
import '../wishes/wish_panel.dart';
import '../profile/profile_panel.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.settings});
  final SettingsController settings;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  Future<void> _addWish() async {
    if (authSession.value != null) {
      setState(() => _index = 1);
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
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.welcome,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(l10n.homeSubtitle),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.forest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.card_giftcard,
                  color: AppColors.sand,
                  size: 36,
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.appSlogan,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: AppColors.ivory,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.favorite_border),
              title: Text(l10n.myWishes),
              trailing: account == null
                  ? Text('${wishes.length}')
                  : const Icon(Icons.chevron_right),
              onTap: () => setState(() => _index = 1),
            ),
          ),
        ],
      ),
      if (account != null)
        WishPanel(key: ValueKey(account.token), account: account)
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
      _Placeholder(icon: Icons.search, text: l10n.searchProducts),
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
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [pages[_index]],
          ),
        ),
      ),
      floatingActionButton: (_index == 0 || (_index == 1 && account == null))
          ? FloatingActionButton(
              onPressed: _addWish,
              tooltip: l10n.addWish,
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: [
          for (var i = 0; i < labels.length; i++)
            NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        Icon(icon, size: 48),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );
}
