import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import '../catalog/catalog_models.dart';
import '../catalog/catalog_offer_ui.dart';
import 'favorites_api.dart';

/// Separate bookmarks from wishes; adding one never notifies a family.
class FavoriteControls extends StatefulWidget {
  const FavoriteControls({
    super.key,
    required this.offer,
    required this.country,
    required this.accountToken,
  });

  final LiveOffer offer;
  final String country;
  final String accountToken;

  @override
  State<FavoriteControls> createState() => _FavoriteControlsState();
}

class _FavoriteControlsState extends State<FavoriteControls> {
  final _api = FavoritesApi();
  Favorites? _favorites;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _perform();
  }

  Future<void> _perform([Future<void> Function(AuthSession)? change]) async {
    final account = authSession.value;
    if (_busy || account?.token != widget.accountToken || account == null)
      return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      if (change != null) await change(account);
      final favorites = await _api.list(account);
      if (mounted && authSession.value?.token == account.token) {
        setState(() => _favorites = favorites);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _failed = true);
        if (change != null) {
          final l10n = AppLocalizations.of(context)!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                error is FavoritesException && error.code == 'limit'
                    ? l10n.favoritesLimit
                    : l10n.authServerError,
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final merchant = widget.offer.merchant.trim();
    final savedProduct = _favorites?.product(widget.offer, widget.country);
    final savedMerchant = _favorites?.merchant(merchant, widget.country);
    final enabled = _favorites != null && !_busy && !_failed;

    if (_failed) {
      return TextButton.icon(
        onPressed: _busy ? null : () => _perform(),
        icon: const Icon(Icons.refresh),
        label: Text(l10n.favoritesRetry),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        if (validOfferLink(widget.offer.productUrl))
          FilterChip(
            avatar: Icon(
              savedProduct == null ? Icons.bookmark_border : Icons.bookmark,
            ),
            label: Text(l10n.favoriteProduct),
            selected: savedProduct != null,
            onSelected: enabled
                ? (_) => _perform((account) {
                    return savedProduct == null
                        ? _api.saveProduct(
                            account,
                            widget.offer,
                            widget.country,
                          )
                        : _api.removeProduct(account, savedProduct.id);
                  })
                : null,
          ),
        if (merchant.isNotEmpty)
          FilterChip(
            avatar: Icon(
              savedMerchant == null ? Icons.star_border : Icons.star,
            ),
            label: Text(l10n.favoriteMerchant),
            selected: savedMerchant != null,
            onSelected: enabled
                ? (_) => _perform((account) {
                    return savedMerchant == null
                        ? _api.saveMerchant(account, merchant, widget.country)
                        : _api.removeMerchant(account, savedMerchant.id);
                  })
                : null,
          ),
      ],
    );
  }
}
