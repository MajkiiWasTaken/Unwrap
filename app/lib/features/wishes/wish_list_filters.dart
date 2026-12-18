enum WishSort { newest, oldest, title, priceAscending, priceDescending }

/// Filters a copy of the authorized wishes without modifying the server order.
List<Map<String, dynamic>> filterWishes(
  Iterable<Map<String, dynamic>> wishes, {
  String query = '',
  WishSort sort = WishSort.newest,
  String? occasion,
}) {
  final words = query.toLowerCase().trim().split(RegExp(r'\s+'));
  final result = wishes.where((wish) {
    if (occasion != null && (wish['event_id'] ?? '') != occasion) {
      return false;
    }

    final names = (wish['recipients'] as List? ?? [])
        .map((recipient) => recipient['display_name'] ?? '')
        .join(' ');
    final searchable = "${wish['title']} ${wish['note'] ?? ''} $names"
        .toLowerCase();
    return words.every(searchable.contains);
  }).toList();

  switch (sort) {
    case WishSort.newest:
      return result;
    case WishSort.oldest:
      return result.reversed.toList();
    case WishSort.title:
      result.sort((a, b) => _title(a).compareTo(_title(b)));
      break;
    case WishSort.priceAscending:
    case WishSort.priceDescending:
      result.sort((a, b) {
        final first = a['price_minor'] as num?;
        final second = b['price_minor'] as num?;
        // Never compare amounts from different currencies.
        if (first == null) return second == null ? 0 : 1;
        if (second == null) return -1;
        final currency = (a['currency'] as String? ?? '').compareTo(
          b['currency'] as String? ?? '',
        );
        if (currency != 0) return currency;
        return sort == WishSort.priceAscending
            ? first.compareTo(second)
            : second.compareTo(first);
      });
      break;
  }
  return result;
}

String _title(Map<String, dynamic> wish) =>
    (wish['title'] as String? ?? '').toLowerCase();
