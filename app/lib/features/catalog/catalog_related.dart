import 'catalog_models.dart';

/// Related results are suggestions from the existing search index, not
/// verified equivalents of the same product.
String relatedOfferQuery(LiveOffer offer) {
  return String.fromCharCodes(offer.title.trim().runes.take(160));
}

List<LiveOffer> relatedOffers(
  LiveOffer selected,
  Iterable<LiveOffer> results, {
  int limit = 4,
}) {
  final seenIds = {selected.id};
  final seenUrls = {selected.productUrl};
  final result = <LiveOffer>[];

  for (final offer in results) {
    if (result.length >= limit) break;
    if (seenIds.contains(offer.id) || seenUrls.contains(offer.productUrl)) {
      continue;
    }
    seenIds.add(offer.id);
    seenUrls.add(offer.productUrl);
    result.add(offer);
  }

  return result;
}
