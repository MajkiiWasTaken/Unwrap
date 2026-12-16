/// Normalize merchant metadata without claiming availability that was not
/// provided. InStock means the seller reports stock, not a physical branch.
enum CatalogAvailability {
  inStock,
  limited,
  outOfStock,
  preOrder,
  backOrder,
  onlineOnly,
  inStoreOnly,
  discontinued,
  unknown,
}

CatalogAvailability catalogAvailability(String? value) {
  if (value == null || value.trim().isEmpty) {
    return CatalogAvailability.unknown;
  }

  final raw = value.trim().toLowerCase();
  final normalized = raw
      .split(RegExp(r'[/#]'))
      .last
      .replaceAll(RegExp(r'[\s_-]+'), '');

  return switch (normalized) {
    'instock' ||
    'available' ||
    'skladem' ||
    'skladom' => CatalogAvailability.inStock,
    'limitedavailability' ||
    'limitedstock' ||
    'omezenéskladovézásoby' => CatalogAvailability.limited,
    'outofstock' ||
    'soldout' ||
    'unavailable' ||
    'nenískladem' ||
    'nieskladom' ||
    'vypredano' ||
    'vyprodáno' ||
    'vypredané' => CatalogAvailability.outOfStock,
    'preorder' || 'presale' || 'předobjednávka' => CatalogAvailability.preOrder,
    'backorder' ||
    'madetoorder' ||
    'naobjednávku' => CatalogAvailability.backOrder,
    'onlineonly' => CatalogAvailability.onlineOnly,
    'instoreonly' => CatalogAvailability.inStoreOnly,
    'discontinued' => CatalogAvailability.discontinued,
    _ => CatalogAvailability.unknown,
  };
}
