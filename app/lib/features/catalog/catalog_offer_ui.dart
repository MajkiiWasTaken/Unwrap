import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import 'catalog_availability.dart';
import 'catalog_models.dart';

String offerMerchant(LiveOffer offer) {
  final name = offer.merchant.trim();
  return name.isNotEmpty ? name : Uri.tryParse(offer.productUrl)?.host ?? '';
}

String? offerPrice(LiveOffer offer, String locale) {
  final price = offer.price?.trim();
  if (price != null && price.isNotEmpty) return price;
  final minor = offer.priceMinor;
  final currency = offer.currency;
  if (minor == null || currency == null || currency.isEmpty) return null;
  return NumberFormat.simpleCurrency(
    locale: locale,
    name: currency,
  ).format(minor / 100);
}

String availabilityLabel(
  AppLocalizations l10n,
  CatalogAvailability availability,
) {
  return switch (availability) {
    CatalogAvailability.inStock => l10n.catalogInStock,
    CatalogAvailability.limited => l10n.catalogLimitedStock,
    CatalogAvailability.outOfStock => l10n.catalogOutOfStock,
    CatalogAvailability.preOrder => l10n.catalogPreOrder,
    CatalogAvailability.backOrder => l10n.catalogBackOrder,
    CatalogAvailability.onlineOnly => l10n.catalogOnlineOnly,
    CatalogAvailability.inStoreOnly => l10n.catalogInStoreOnly,
    CatalogAvailability.discontinued => l10n.catalogDiscontinued,
    CatalogAvailability.unknown => l10n.catalogAvailabilityUnknown,
  };
}

class OfferAvailability extends StatelessWidget {
  const OfferAvailability({super.key, required this.offer});

  final LiveOffer offer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final availability = catalogAvailability(offer.delivery);
    final color = switch (availability) {
      CatalogAvailability.inStock => theme.colorScheme.primary,
      CatalogAvailability.outOfStock ||
      CatalogAvailability.discontinued => theme.colorScheme.error,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    final icon = switch (availability) {
      CatalogAvailability.inStock => Icons.check_circle_outline,
      CatalogAvailability.outOfStock ||
      CatalogAvailability.discontinued => Icons.remove_circle_outline,
      _ => Icons.info_outline,
    };

    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            availabilityLabel(l10n, availability),
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

bool validOfferLink(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

Future<void> copyOfferLink(BuildContext context, LiveOffer offer) async {
  final l10n = AppLocalizations.of(context)!;
  try {
    await Clipboard.setData(ClipboardData(text: offer.productUrl));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.liveLinkCopied)));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.authServerError)));
    }
  }
}

Future<void> openOfferLink(BuildContext context, LiveOffer offer) async {
  if (!validOfferLink(offer.productUrl)) return;
  try {
    if (await launchUrl(
      Uri.parse(offer.productUrl),
      mode: LaunchMode.externalApplication,
    ))
      return;
  } catch (_) {
    // Desktop systems may not have a default browser registered.
  }
  if (context.mounted) await copyOfferLink(context, offer);
}
