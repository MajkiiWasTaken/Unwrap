import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_screen.dart';
import '../auth/auth_session.dart';
import '../favorites/favorites_screen.dart';
import '../wishes/wish_editor.dart';
import '../wishes/wish_photo.dart';
import 'catalog_api.dart';
import 'catalog_models.dart';
import 'catalog_offer_ui.dart';
import 'product_detail_screen.dart';
import 'link_import_dialog.dart';
import 'catalog_refresh.dart';

class CatalogPanel extends StatefulWidget {
  const CatalogPanel({
    super.key,
    this.api,
    this.initialQuery = '',
    this.refreshInterval = const Duration(seconds: 60),
  });

  final LiveCatalogApi? api;
  final String initialQuery;
  final Duration refreshInterval;

  @override
  State<CatalogPanel> createState() => _CatalogPanelState();
}

class _CatalogPanelState extends State<CatalogPanel>
    with WidgetsBindingObserver {
  static const _maxRefreshPages = 2;

  late final _api = widget.api ?? LiveCatalogApi();
  final _scrollController = ScrollController();
  final _refreshIndicatorKey = GlobalKey<RefreshIndicatorState>();
  final _search = TextEditingController();
  final _brand = TextEditingController();

  List<LiveOffer> _products = [];
  String _category = '';
  String _country = 'cz';
  String? _merchantFilter;
  String? _error;
  bool _loading = false;
  bool _searched = false;
  bool _saving = false;
  bool _hasMore = false;
  int _nextPage = 0;
  int _loadedLimit = liveCatalogPageSize;
  int _requestId = 0;
  Timer? _debounce;
  Timer? _refreshTimer;
  bool _refreshing = false;
  bool _foreground = true;
  String? _activeToken;
  bool _filtersExpanded = false;
  List<String> _recentQueries = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _activeToken = authSession.value?.token;
    _search.text = widget.initialQuery;
    authSession.addListener(_onAccountChanged);
    unawaited(_loadHistory());
    if (_activeToken != null) {
      _scheduleSearch();
    }
    _startRefreshTimer();
  }

  void _startRefreshTimer() {
    _refreshTimer?.cancel();
    if (!_foreground) return;
    _refreshTimer = Timer.periodic(
      widget.refreshInterval,
      (_) => unawaited(_refreshCatalog()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _startRefreshTimer();
    if (_foreground) {
      unawaited(_refreshCatalog());
    }
  }

  void _onAccountChanged() {
    final token = authSession.value?.token;
    if (token == _activeToken) return;

    _activeToken = token;
    _debounce?.cancel();
    _requestId++;
    setState(() {
      _products = [];
      _merchantFilter = null;
      _recentQueries = [];
      _searched = false;
      _loading = false;
      _error = null;
      _hasMore = false;
      _nextPage = 0;
      _loadedLimit = liveCatalogPageSize;
    });
    if (token != null) {
      unawaited(_loadHistory());
      _scheduleSearch();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    authSession.removeListener(_onAccountChanged);
    _refreshTimer?.cancel();
    _debounce?.cancel();
    _scrollController.dispose();
    _search.dispose();
    _brand.dispose();
    super.dispose();
  }

  String? get _historyKey {
    final id = authSession.value?.userId;
    return id == null ? null : 'unwrap.catalog.history.$id';
  }

  Future<void> _loadHistory() async {
    final key = _historyKey;
    if (key == null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      final values = preferences.getStringList(key) ?? [];
      if (mounted && _historyKey == key) {
        setState(() => _recentQueries = values.take(6).toList());
      }
    } catch (_) {
      // History is optional and must never block the catalog.
    }
  }

  Future<void> _rememberQuery(String value) async {
    final key = _historyKey;
    final query = value.trim();
    if (key == null || query.isEmpty || !mounted) return;
    final updated = [
      query,
      ..._recentQueries.where(
        (item) => item.toLowerCase() != query.toLowerCase(),
      ),
    ].take(6).toList();
    setState(() => _recentQueries = updated);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setStringList(key, updated);
    } catch (_) {}
  }

  Future<void> _clearHistory() async {
    final key = _historyKey;
    setState(() => _recentQueries = []);
    if (key == null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(key);
    } catch (_) {}
  }

  Map<String, String> _categoryNames(AppLocalizations l10n) {
    return {
      '': l10n.catalogAll,
      'electronics': l10n.liveElectronics,
      'fashion': l10n.liveFashion,
      'home': l10n.liveHome,
      'sport': l10n.liveSport,
      'beauty': l10n.liveBeauty,
      'gaming': l10n.liveGaming,
      'hobbies': l10n.liveHobbies,
      'books': l10n.liveBooks,
      'toys': l10n.liveToys,
      'garden': l10n.liveGarden,
      'automotive': l10n.liveAutomotive,
    };
  }

  String _query(AppLocalizations l10n) {
    final categories = _categoryNames(l10n);
    return [
      _search.text.trim(),
      _brand.text.trim(),
      if (_category.isNotEmpty) categories[_category]!,
    ].where((part) => part.isNotEmpty).join(' ');
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    if (authSession.value != null && !_saving) {
      _requestId++;
      setState(() {
        _loading = true;
        _hasMore = false;
      });
      _debounce = Timer(
        const Duration(milliseconds: 350),
        () => _submitSearch(prompt: false),
      );
    }
  }

  /// Debounced local search no longer consumes any provider credits.
  Future<void> _submitSearch({bool append = false, bool prompt = true}) async {
    if (_saving) {
      if (_loading) setState(() => _loading = false);
      return;
    }
    if (append && _loading) {
      return;
    }
    _debounce?.cancel();

    final l10n = AppLocalizations.of(context)!;
    final query = _query(l10n);
    if (query.runes.length > 160) {
      setState(() => _loading = false);
      _showMessage(l10n.liveEnterSearch);
      return;
    }

    final requestId = ++_requestId;
    final country = _country;
    final merchant = _merchantFilter;
    if (!append) {
      _nextPage = 0;
      _loadedLimit = liveCatalogPageSize;
    }

    setState(() {
      _loading = true;
      if (!append) {
        _products = [];
        _hasMore = false;
      }
      _searched = true;
      _error = null;
    });

    try {
      final account =
          authSession.value ?? (prompt ? await _getAccount() : null);
      if (!mounted || requestId != _requestId || account == null) {
        return;
      }

      final page = await _fetchPage(
        query: query,
        country: country,
        token: account.token,
        page: _nextPage,
        merchant: merchant,
      );

      if (mounted &&
          requestId == _requestId &&
          authSession.value?.token == account.token) {
        setState(() {
          if (append) {
            _loadedLimit += liveCatalogPageSize;
          }
          _products = mergeCatalogOffers(
            _products,
            page.products,
          ).take(_loadedLimit).toList();
          _nextPage++;
          _hasMore = page.hasMore;
        });
        final enteredQuery = _search.text.trim();
        final fromDashboard =
            widget.initialQuery.isNotEmpty &&
            enteredQuery == widget.initialQuery;
        if (!append && (prompt || fromDashboard) && enteredQuery.isNotEmpty) {
          unawaited(_rememberQuery(enteredQuery));
        }
      }
    } on LiveCatalogException catch (error) {
      if (mounted && requestId == _requestId) {
        setState(() => _error = error.code);
      }
    } catch (_) {
      if (mounted && requestId == _requestId) {
        setState(() => _error = 'server');
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _loading = false);
      }
    }
  }

  bool get _isScrolling =>
      _scrollController.hasClients &&
      _scrollController.position.isScrollingNotifier.value;

  bool get _awayFromTop =>
      _scrollController.hasClients && _scrollController.offset > 16;

  /// Keep the current results visible throughout the network request.
  /// A refresh never opens login dialogs or resets the scroll controller.
  Future<void> _refreshCatalog({bool manual = false}) async {
    if (!mounted || !_foreground || _loading || _saving || _refreshing) {
      return;
    }
    if (!manual &&
        (_isScrolling || ModalRoute.of(context)?.isCurrent == false)) {
      return;
    }

    final account = authSession.value;
    if (account == null) return;
    final query = _query(AppLocalizations.of(context)!);
    if (query.runes.length > 160) return;

    final requestId = _requestId;
    final country = _country;
    final merchant = _merchantFilter;
    final loadedPages = _nextPage;
    final refreshPages = loadedPages.clamp(1, _maxRefreshPages).toInt();
    final fresh = <LiveOffer>[];
    var hasMore = false;
    var pagesRead = 0;
    _refreshing = true;

    bool isCurrent() =>
        mounted &&
        _foreground &&
        requestId == _requestId &&
        authSession.value?.token == account.token &&
        _country == country &&
        _merchantFilter == merchant;

    try {
      for (var page = 0; page < refreshPages; page++) {
        final response = await _fetchPage(
          query: query,
          country: country,
          token: account.token,
          page: page,
          merchant: merchant,
        );
        if (!isCurrent()) return;

        fresh.addAll(response.products);
        pagesRead++;
        hasMore = response.hasMore;
        if (!hasMore) break;
      }

      if (!isCurrent() || _saving || (!manual && _isScrolling)) return;

      final preserveOrder = !manual && _awayFromTop;
      final completeWindow = !hasMore || pagesRead >= loadedPages;
      setState(() {
        _products = refreshCatalogOffers(
          existing: _products,
          incoming: fresh,
          preserveOrder: preserveOrder,
          refreshedAllLoadedPages: completeWindow,
          maxItems: _loadedLimit,
        );
        _searched = true;
        _error = null;
        if (completeWindow) {
          _nextPage = pagesRead;
          _hasMore = hasMore;
        }
      });
    } catch (_) {
      // A transient error must never erase the current catalog. A manual
      // refresh gets a short message; background refresh fails quietly.
      if (isCurrent() && manual) {
        _showMessage(AppLocalizations.of(context)!.authServerError);
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<LiveCatalogPage> _fetchPage({
    required String query,
    required String country,
    required String token,
    required int page,
    required String? merchant,
  }) {
    return merchant == null
        ? _api.search(query: query, country: country, token: token, page: page)
        : _api.searchMerchant(
            merchant: merchant,
            query: query,
            country: country,
            token: token,
            page: page,
          );
  }

  Future<void> _openFavorites() async {
    final account = await _getAccount();
    if (!mounted || account == null || _saving) return;
    final selection = await Navigator.of(context).push<FavoriteSelection>(
      MaterialPageRoute(builder: (_) => FavoritesScreen(account: account)),
    );
    if (!mounted ||
        selection == null ||
        authSession.value?.token != account.token)
      return;

    final product = selection.product;
    if (product != null) {
      await _openDetail(product.offer, country: product.country);
      return;
    }
    final merchant = selection.merchant;
    if (merchant != null) {
      _search.clear();
      _brand.clear();
      setState(() {
        _country = merchant.country;
        _category = '';
        _merchantFilter = merchant.merchant;
        _filtersExpanded = false;
      });
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      await _submitSearch();
    }
  }

  Future<void> _importLink() async {
    final l10n = AppLocalizations.of(context)!;
    final url = await showDialog<String>(
      context: context,
      builder: (_) => const LinkImportDialog(),
    );

    if (!mounted || url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        url.length > 2048) {
      _showMessage(l10n.wishInvalid);
      return;
    }

    final account = await _getAccount();
    if (!mounted || account == null) return;
    setState(() => _saving = true);

    LiveOffer offer;
    try {
      offer = await _api.preview(url, account.token);
    } catch (_) {
      if (!mounted) return;
      _showMessage(l10n.catalogPreviewFailed);
      // A blocked page can still be saved by filling out the wish manually.
      offer = LiveOffer(
        id: url,
        title: '',
        merchant: uri.host,
        brand: null,
        price: null,
        priceMinor: null,
        currency: null,
        imageUrl: '',
        productUrl: url,
        delivery: null,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted && authSession.value?.token == account.token)
      await _addProduct(offer);
  }

  Future<AuthSession?> _getAccount() async {
    if (authSession.value != null) {
      return authSession.value;
    }

    final l10n = AppLocalizations.of(context)!;
    final register = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.catalogAccountRequired),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.signIn),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.authRegister),
          ),
        ],
      ),
    );

    if (!mounted || register == null) {
      return null;
    }

    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => AuthScreen(register: register)));

    return authSession.value;
  }

  /// Products are converted to ordinary wishes using the existing editor.
  Future<void> _addProduct(LiveOffer product, {String? country}) async {
    if (_saving) {
      return;
    }

    setState(() => _saving = true);

    try {
      final account = await _getAccount();
      if (!mounted || account == null) {
        return;
      }

      final headers = {
        'Authorization': 'Bearer ${account.token}',
        'Content-Type': 'application/json',
      };

      final responses = await Future.wait([
        http.get(Uri.parse('$apiBase/api/v1/me'), headers: headers),
        http.get(Uri.parse('$apiBase/api/v1/families'), headers: headers),
      ]).timeout(const Duration(seconds: 10));

      if (responses.any((response) => response.statusCode != 200)) {
        throw StateError('Could not load account');
      }

      if (!mounted || authSession.value?.token != account.token) {
        return;
      }

      final user = jsonDecode(responses[0].body) as Map<String, dynamic>;
      final families = jsonDecode(responses[1].body) as List<dynamic>;
      final fallbackCurrency = switch (country ?? _country) {
        'cz' => 'CZK',
        'gb' => 'GBP',
        'us' => 'USD',
        _ => 'EUR',
      };

      final draft = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => WishEditor(
            wish: null,
            draft: product.toWishDraft(fallbackCurrency),
            families: families,
            user: user['id'] as String,
            headers: headers,
          ),
        ),
      );

      if (!mounted ||
          draft == null ||
          authSession.value?.token != account.token) {
        return;
      }

      final response = await http
          .post(
            Uri.parse('$apiBase/api/v1/wishes'),
            headers: headers,
            body: jsonEncode(draft),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 201) {
        throw StateError('Could not create wish');
      }

      if (mounted) {
        _showMessage(AppLocalizations.of(context)!.catalogWishSaved);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(AppLocalizations.of(context)!.authServerError);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _filters(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final enabled = !_saving;
    final activeFilters =
        (_brand.text.trim().isNotEmpty ? 1 : 0) +
        (_category.isNotEmpty ? 1 : 0) +
        (_country != 'cz' ? 1 : 0) +
        (_merchantFilter != null ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _search,
          enabled: enabled,
          maxLength: 100,
          textInputAction: TextInputAction.search,
          onChanged: (_) {
            setState(() {});
            _scheduleSearch();
          },
          onSubmitted: (_) => _submitSearch(),
          decoration: InputDecoration(
            labelText: l10n.catalogSearch,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.catalogClear,
                    onPressed: enabled
                        ? () {
                            _search.clear();
                            setState(() {});
                            _scheduleSearch();
                          }
                        : null,
                    icon: const Icon(Icons.close),
                  ),
            counterText: '',
          ),
        ),
        if (_merchantFilter != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              avatar: const Icon(Icons.storefront_outlined, size: 18),
              label: Text(_merchantFilter!, overflow: TextOverflow.ellipsis),
              onDeleted: enabled
                  ? () {
                      setState(() => _merchantFilter = null);
                      _scheduleSearch();
                    }
                  : null,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: enabled ? () => _submitSearch() : null,
                icon: const Icon(Icons.search),
                label: Text(l10n.catalogSubmit),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: enabled
                  ? () => setState(() => _filtersExpanded = !_filtersExpanded)
                  : null,
              icon: const Icon(Icons.tune),
              label: Text(
                activeFilters == 0
                    ? l10n.catalogFilters
                    : '${l10n.catalogFilters} ($activeFilters)',
              ),
            ),
            IconButton(
              tooltip: l10n.catalogImportLink,
              icon: const Icon(Icons.link),
              onPressed: enabled ? _importLink : null,
            ),
          ],
        ),
        if (_filtersExpanded) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _brand,
            enabled: enabled,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: l10n.liveBrandOptional,
              counterText: '',
            ),
            onChanged: (_) {
              setState(() {});
              _scheduleSearch();
            },
            onSubmitted: (_) => _submitSearch(),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('category-$_category'),
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.catalogCategory),
            items: [
              for (final entry in _categoryNames(l10n).entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: enabled
                ? (value) {
                    setState(() => _category = value ?? '');
                    _scheduleSearch();
                  }
                : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('country-$_country'),
            initialValue: _country,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.liveMarket),
            items: [
              DropdownMenuItem(value: 'cz', child: Text(l10n.liveCzechia)),
              DropdownMenuItem(value: 'sk', child: Text(l10n.liveSlovakia)),
              DropdownMenuItem(value: 'de', child: Text(l10n.liveGermany)),
              DropdownMenuItem(value: 'gb', child: Text(l10n.liveUK)),
              DropdownMenuItem(value: 'us', child: Text(l10n.liveUSA)),
            ],
            onChanged: enabled
                ? (value) {
                    setState(() {
                      _country = value ?? 'cz';
                      _merchantFilter = null;
                    });
                    _scheduleSearch();
                  }
                : null,
          ),
          if (activeFilters > 0)
            TextButton(
              onPressed: enabled
                  ? () {
                      _brand.clear();
                      setState(() {
                        _category = '';
                        _country = 'cz';
                        _merchantFilter = null;
                      });
                      _scheduleSearch();
                    }
                  : null,
              child: Text(l10n.catalogResetFilters),
            ),
        ],
        if (_search.text.trim().isEmpty && _recentQueries.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(l10n.catalogRecentSearches)),
              TextButton(
                onPressed: _clearHistory,
                child: Text(l10n.catalogClearHistory),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final query in _recentQueries)
                ActionChip(
                  label: Text(
                    query,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: enabled
                      ? () {
                          _search.text = query;
                          _submitSearch();
                        }
                      : null,
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _openDetail(LiveOffer offer, {String? country}) async {
    final account = authSession.value;
    if (_saving || account == null) return;

    final selected = await Navigator.of(context).push<LiveOffer>(
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          offer: offer,
          api: _api,
          country: country ?? _country,
          accountToken: account.token,
        ),
      ),
    );

    if (!mounted ||
        selected == null ||
        authSession.value?.token != account.token)
      return;

    await _addProduct(selected, country: country);
  }

  Widget _productCard(BuildContext context, LiveOffer product) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final merchant = offerMerchant(product);
    final price = offerPrice(product, l10n.localeName);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _saving ? null : () => _openDetail(product),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 82,
                    height: 82,
                    child: CatalogPhoto(
                      url: product.imageUrl,
                      thumbnailWidth: 240,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (merchant.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            merchant,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          price ?? l10n.catalogPriceUnknown,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        OfferAvailability(offer: product),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: _saving ? null : () => _openDetail(product),
                    icon: const Icon(Icons.info_outline, size: 18),
                    label: Text(l10n.catalogDetail),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: _saving ? null : () => _addProduct(product),
                    icon: const Icon(Icons.favorite_border, size: 18),
                    label: Text(l10n.catalogAddShort),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _errorText(AppLocalizations l10n) {
    return switch (_error) {
      'catalog_not_configured' => l10n.liveNotConfigured,
      'catalog_empty_index' => l10n.catalogNoFeeds,
      'catalog_limit' => l10n.liveLimit,
      'catalog_busy' => l10n.liveBusy,
      _ => l10n.authServerError,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final productIndexes = {
      for (var index = 0; index < _products.length; index++)
        _products[index].id: index,
    };

    return RefreshIndicator(
      key: _refreshIndicatorKey,
      onRefresh: () => _refreshCatalog(manual: true),
      child: CustomScrollView(
        controller: _scrollController,
        cacheExtent: 180,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.explore,
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.favorites,
                        onPressed: _saving ? null : _openFavorites,
                        icon: const Icon(Icons.bookmarks_outlined),
                      ),
                      IconButton(
                        tooltip: l10n.catalogRefresh,
                        onPressed:
                            authSession.value == null || _loading || _saving
                            ? null
                            : () => _refreshIndicatorKey.currentState?.show(),
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _filters(context),
                  const SizedBox(height: 24),
                  if (_loading || _saving) const LinearProgressIndicator(),
                  if (_error != null)
                    Text(
                      _errorText(l10n),
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  else if (!_loading && _searched && _products.isEmpty)
                    Text(l10n.catalogEmpty)
                  else if (_products.isNotEmpty) ...[
                    Text(
                      l10n.livePriceNotice,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final product = _products[index];
                  return Padding(
                    key: ValueKey(product.id),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _productCard(context, product),
                  );
                },
                childCount: _products.length,
                findChildIndexCallback: (key) =>
                    key is ValueKey<String> ? productIndexes[key.value] : null,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            sliver: SliverToBoxAdapter(
              child: _hasMore && !_loading
                  ? OutlinedButton(
                      onPressed: () => _submitSearch(append: true),
                      child: Text(l10n.catalogMore),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}
