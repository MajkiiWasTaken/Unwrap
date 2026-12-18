import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../catalog/catalog_offer_ui.dart';
import '../wishes/wish_photo.dart';
import 'favorites_api.dart';
import 'price_history_dialog.dart';

/// Return a bookmark to the catalog so navigation preserves search and editor behavior.
class FavoriteSelection {
  const FavoriteSelection.product(this.product) : merchant = null;
  const FavoriteSelection.merchant(this.merchant) : product = null;
  final FavoriteProduct? product;
  final FavoriteMerchant? merchant;
}

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, required this.account, this.api});

  final AuthSession account;
  final FavoritesApi? api;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late final _api = widget.api ?? FavoritesApi();
  Favorites? _favorites;
  bool _busy = false;
  bool _failed = false;
  bool _shops = false;

  bool get _signedIn => authSession.value?.token == widget.account.token;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() => _perform(() async {});

  Future<void> _perform(Future<void> Function() change) async {
    if (_busy || !_signedIn) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await change();
      final favorites = await _api.list(widget.account);
      if (mounted && _signedIn) setState(() => _favorites = favorites);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _product(BuildContext context, FavoriteProduct item) {
    final l10n = AppLocalizations.of(context)!;
    final price = offerPrice(item.offer, l10n.localeName);
    final latest = item.latestPriceMinor;
    final currency = item.latestCurrency;
    final observed = latest != null && currency != null
        ? formatWatchedPrice(latest, currency, l10n.localeName)
        : null;
    return Card(
      child: ListTile(
        leading: SizedBox(
          width: 52,
          height: 52,
          child: CatalogPhoto(url: item.offer.imageUrl, thumbnailWidth: 160),
        ),
        title: Text(
          item.offer.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [offerMerchant(item.offer), if (price != null) price].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (observed != null)
              Text(
                '${l10n.favoriteLastObserved}: $observed',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (item.priceDropped)
              Text(
                l10n.favoritePriceDropped,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
          ],
        ),
        onTap: _busy
            ? null
            : () => Navigator.pop(context, FavoriteSelection.product(item)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.favoritePriceHistory,
              icon: const Icon(Icons.show_chart),
              onPressed: _busy
                  ? null
                  : () => showPriceHistory(context, _api, widget.account, item),
            ),
            IconButton(
              tooltip: l10n.favoriteRemove,
              icon: const Icon(Icons.bookmark_remove_outlined),
              onPressed: _busy
                  ? null
                  : () => _perform(
                      () => _api.removeProduct(widget.account, item.id),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _merchant(BuildContext context, FavoriteMerchant item) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.storefront_outlined),
        title: Text(item.merchant),
        subtitle: Text(item.country.toUpperCase()),
        onTap: _busy
            ? null
            : () => Navigator.pop(context, FavoriteSelection.merchant(item)),
        trailing: IconButton(
          tooltip: l10n.favoriteRemove,
          icon: const Icon(Icons.star_border),
          onPressed: _busy
              ? null
              : () => _perform(
                  () => _api.removeMerchant(widget.account, item.id),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<AuthSession?>(
      valueListenable: authSession,
      builder: (context, account, _) {
        final products = _favorites?.products ?? const <FavoriteProduct>[];
        final merchants = _favorites?.merchants ?? const <FavoriteMerchant>[];
        return Scaffold(
          appBar: AppBar(title: Text(l10n.favorites)),
          body: !_signedIn
              ? Center(child: Text(l10n.catalogAccountRequired))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.all(16),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      ChoiceChip(
                                        label: Text(l10n.favoriteProducts),
                                        selected: !_shops,
                                        onSelected: (_) =>
                                            setState(() => _shops = false),
                                      ),
                                      ChoiceChip(
                                        label: Text(l10n.favoriteMerchants),
                                        selected: _shops,
                                        onSelected: (_) =>
                                            setState(() => _shops = true),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (!_shops)
                                    Text(
                                      l10n.favoriteSnapshotHint,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  if (_busy) const LinearProgressIndicator(),
                                  if (_failed)
                                    TextButton.icon(
                                      onPressed: _busy ? null : _load,
                                      icon: const Icon(Icons.refresh),
                                      label: Text(l10n.favoritesRetry),
                                    ),
                                  if (!_busy &&
                                      !_failed &&
                                      (_shops
                                          ? merchants.isEmpty
                                          : products.isEmpty))
                                    Text(l10n.favoritesEmpty),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            sliver: SliverList.builder(
                              itemCount: _shops
                                  ? merchants.length
                                  : products.length,
                              itemBuilder: (context, index) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _shops
                                    ? _merchant(context, merchants[index])
                                    : _product(context, products[index]),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
