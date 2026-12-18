class CatalogCategory {
  const CatalogCategory({
    required this.slug,
    required this.nameCs,
    required this.nameEn,
  });

  factory CatalogCategory.fromJson(Map<String, dynamic> json) {
    return CatalogCategory(
      slug: json['slug'] as String,
      nameCs: json['name_cs'] as String,
      nameEn: json['name_en'] as String,
    );
  }

  final String slug;
  final String nameCs;
  final String nameEn;

  String name(String language) => language == 'cs' ? nameCs : nameEn;
}

class CatalogProduct {
  const CatalogProduct({
    required this.id,
    required this.titleCs,
    required this.titleEn,
    required this.brand,
    required this.category,
    required this.productUrl,
    required this.priceMinor,
    required this.currency,
    required this.isDemo,
  });

  factory CatalogProduct.fromJson(Map<String, dynamic> json) {
    return CatalogProduct(
      id: json['id'] as String,
      titleCs: json['title_cs'] as String,
      titleEn: json['title_en'] as String,
      brand: json['brand'] as String,
      category: json['category'] as String,
      productUrl: json['product_url'] as String,
      priceMinor: json['price_minor'] as int?,
      currency: json['currency'] as String,
      isDemo: json['is_demo'] as bool,
    );
  }

  final String id;
  final String titleCs;
  final String titleEn;
  final String brand;
  final String category;
  final String productUrl;
  final int? priceMinor;
  final String currency;
  final bool isDemo;

  String title(String language) => language == 'cs' ? titleCs : titleEn;

  /// Save a snapshot rather than linking a wish to a changeable catalog entry.
  Map<String, dynamic> toWishDraft(String language) {
    final name = title(language);
    final alreadyIncludesBrand = name.toLowerCase().contains(
      brand.toLowerCase(),
    );

    final fullName = alreadyIncludesBrand ? name : '$brand $name';

    return {
      'title': fullName.runes.length <= 160 ? fullName : name,
      'product_url': productUrl,
      'price_minor': priceMinor,
      'currency': currency,
    };
  }
}

class CatalogPage {
  const CatalogPage({
    required this.products,
    required this.categories,
    required this.brands,
    required this.hasMore,
  });

  factory CatalogPage.fromJson(Map<String, dynamic> json) {
    final products = (json['products'] as List)
        .map((item) => CatalogProduct.fromJson(item as Map<String, dynamic>))
        .toList();
    final categories = (json['categories'] as List)
        .map((item) => CatalogCategory.fromJson(item as Map<String, dynamic>))
        .toList();

    return CatalogPage(
      products: products,
      categories: categories,
      brands: List<String>.from(json['brands'] as List),
      hasMore: json['has_more'] as bool,
    );
  }

  final List<CatalogProduct> products;
  final List<CatalogCategory> categories;
  final List<String> brands;
  final bool hasMore;
}

/// A live offer is a snapshot from a specific merchant, not a local product.
class LiveOffer {
  const LiveOffer({
    required this.id,
    required this.title,
    required this.merchant,
    required this.brand,
    required this.price,
    required this.priceMinor,
    required this.currency,
    required this.imageUrl,
    required this.productUrl,
    required this.delivery,
  });

  factory LiveOffer.fromJson(Map<String, dynamic> json) {
    return LiveOffer(
      id: json['id'] as String,
      title: json['title'] as String,
      merchant: json['merchant'] as String,
      brand: json['brand'] as String?,
      price: json['price'] as String?,
      priceMinor: json['price_minor'] as int?,
      currency: json['currency'] as String?,
      imageUrl: json['image_url'] as String,
      productUrl: json['product_url'] as String,
      delivery: json['delivery'] as String?,
    );
  }

  final String id;
  final String title;
  final String merchant;
  final String? brand;
  final String? price;
  final int? priceMinor;
  final String? currency;
  final String imageUrl;
  final String productUrl;
  final String? delivery;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'merchant': merchant,
    'brand': brand,
    'price': price,
    'price_minor': priceMinor,
    'currency': currency,
    'image_url': imageUrl,
    'product_url': productUrl,
    'delivery': delivery,
  };

  Map<String, dynamic> toWishDraft(String defaultCurrency) {
    const supportedCurrencies = {'CZK', 'EUR', 'USD', 'GBP'};
    final sourceCurrency = currency?.toUpperCase();
    final knownCurrency = supportedCurrencies.contains(sourceCurrency);
    final fallback = supportedCurrencies.contains(defaultCurrency)
        ? defaultCurrency
        : 'CZK';

    // Do not relabel an unknown foreign price as a different currency.
    return {
      'title': String.fromCharCodes(title.runes.take(160)),
      'product_url': productUrl,
      'image_url': imageUrl,
      'price_minor': knownCurrency ? priceMinor : null,
      'currency': knownCurrency ? sourceCurrency : fallback,
    };
  }
}
