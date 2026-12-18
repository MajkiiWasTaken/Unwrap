import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../favorites/favorite_controls.dart';
import '../wishes/wish_photo.dart';
import 'catalog_api.dart';
import 'catalog_models.dart';
import 'catalog_offer_ui.dart';
import 'catalog_related.dart';

/// A detail page for one specific merchant offer. Opening this page itself
/// does not trigger a scrape or create a wish.
class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({
    super.key,
    required this.offer,
    required this.api,
    required this.country,
    required this.accountToken,
  });

  final LiveOffer offer;
  final LiveCatalogApi api;
  final String country;
  final String accountToken;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late LiveOffer _offer = widget.offer;
  final _scroll = ScrollController();
  List<LiveOffer>? _related;
  bool _loading = false;
  bool _failed = false;
  int _revision = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRelated() async {
    final account = authSession.value;
    if (account == null || account.token != widget.accountToken || _loading) {
      return;
    }
    final revision = ++_revision;
    final selected = _offer;
    setState(() {
      _loading = true;
      _failed = false;
    });

    try {
      final page = await widget.api.search(
        query: relatedOfferQuery(selected),
        country: widget.country,
        token: account.token,
      );
      if (!mounted ||
          revision != _revision ||
          authSession.value?.token != account.token)
        return;

      setState(() => _related = relatedOffers(selected, page.products));
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted && revision == _revision) {
        setState(() => _loading = false);
      }
    }
  }

  void _selectOffer(LiveOffer offer) {
    _revision++;
    setState(() {
      _offer = offer;
      _related = null;
      _loading = false;
      _failed = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<AuthSession?>(
      valueListenable: authSession,
      builder: (context, session, _) {
        final allowed = session?.token == widget.accountToken;
        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.catalogDetail),
            actions: [
              if (allowed && validOfferLink(_offer.productUrl))
                IconButton(
                  tooltip: l10n.liveCopyLink,
                  onPressed: () => copyOfferLink(context, _offer),
                  icon: const Icon(Icons.copy_outlined),
                ),
            ],
          ),
          body: allowed
              ? _body(context, l10n)
              : Center(child: Text(l10n.catalogAccountRequired)),
          bottomNavigationBar: allowed
              ? SafeArea(
                  minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(context, _offer),
                          icon: const Icon(Icons.favorite_border),
                          label: Text(l10n.catalogAdd),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final price = offerPrice(_offer, l10n.localeName);
    final brand = _offer.brand?.trim() ?? '';

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: [
              if (isCatalogImage(_offer.imageUrl)) ...[
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    height: 240,
                    child: CatalogPhoto(
                      url: _offer.imageUrl,
                      thumbnailWidth: 800,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              if (brand.isNotEmpty &&
                  !_offer.title.toLowerCase().contains(brand.toLowerCase()))
                Text(brand, style: theme.textTheme.labelLarge),
              Text(_offer.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.storefront_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(offerMerchant(_offer))),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                price ?? l10n.catalogPriceUnknown,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              OfferAvailability(offer: _offer),
              const SizedBox(height: 8),
              Text(l10n.livePriceNotice, style: theme.textTheme.bodySmall),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: validOfferLink(_offer.productUrl)
                    ? () => openOfferLink(context, _offer)
                    : null,
                icon: const Icon(Icons.open_in_new),
                label: Text(l10n.liveOpenLink),
              ),
              const SizedBox(height: 10),
              FavoriteControls(
                key: ValueKey((widget.country, _offer.productUrl)),
                offer: _offer,
                country: widget.country,
                accountToken: widget.accountToken,
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              Text(l10n.catalogRelated, style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(l10n.catalogRelatedHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              if (_loading)
                const LinearProgressIndicator()
              else if (_related == null || _failed)
                OutlinedButton.icon(
                  onPressed: _loadRelated,
                  icon: const Icon(Icons.search),
                  label: Text(
                    _failed ? l10n.authRetry : l10n.catalogFindRelated,
                  ),
                )
              else if (_related!.isEmpty)
                Text(l10n.catalogEmpty)
              else
                for (final offer in _related!)
                  _relatedCard(context, l10n, offer),
            ],
          ),
        ),
      ),
    );
  }

  Widget _relatedCard(
    BuildContext context,
    AppLocalizations l10n,
    LiveOffer offer,
  ) {
    final price = offerPrice(offer, l10n.localeName);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => _selectOffer(offer),
          leading: SizedBox(
            width: 48,
            height: 48,
            child: CatalogPhoto(url: offer.imageUrl, thumbnailWidth: 160),
          ),
          title: Text(
            offer.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [offerMerchant(offer), if (price != null) price].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
        ),
      ),
    );
  }
}
