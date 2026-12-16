import 'catalog_models.dart';

/// Offset-based search results can change while the crawler publishes offers.
/// Keep one card per offer ID, with the most recently received values.
List<LiveOffer> mergeCatalogOffers(
  List<LiveOffer> existing,
  List<LiveOffer> incoming,
) {
  final offers = <String, LiveOffer>{
    for (final offer in existing) offer.id: offer,
  };

  for (final offer in incoming) {
    offers[offer.id] = offer;
  }

  return offers.values.toList();
}

/// While scrolling, retain the previous card order and update matching offers
/// in place. Newly discovered products are appended instead of shifting cards
/// above the viewport. At the top, use the fresh search order.
List<LiveOffer> refreshCatalogOffers({
  required List<LiveOffer> existing,
  required List<LiveOffer> incoming,
  required bool preserveOrder,
  required bool refreshedAllLoadedPages,
  int? maxItems,
}) {
  final List<LiveOffer> result;
  if (preserveOrder) {
    result = mergeCatalogOffers(existing, incoming);
  } else if (refreshedAllLoadedPages) {
    result = mergeCatalogOffers(const [], incoming);
  } else {
    final freshIds = incoming.map((offer) => offer.id).toSet();
    result = mergeCatalogOffers(
      incoming,
      existing.where((offer) => !freshIds.contains(offer.id)).toList(),
    );
  }

  // Background refresh must not silently expand the number of loaded cards.
  return maxItems == null ? result : result.take(maxItems).toList();
}
