import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import 'favorites_api.dart';

String formatWatchedPrice(int minor, String currency, String locale) {
  return NumberFormat.simpleCurrency(
    locale: locale,
    name: currency,
  ).format(minor / 100);
}

Future<void> showPriceHistory(
  BuildContext context,
  FavoritesApi api,
  AuthSession account,
  FavoriteProduct product,
) {
  final history = api.history(account, product.id);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.favoritePriceHistory),
      content: FutureBuilder<List<FavoritePricePoint>>(
        future: history,
        builder: (context, snapshot) {
          final l10n = AppLocalizations.of(context)!;
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError || authSession.value?.token != account.token) {
            return Text(l10n.authServerError);
          }
          final all = snapshot.data ?? [];
          if (all.isEmpty) return Text(l10n.favoriteNoPriceHistory);

          // Avoid comparing different currencies when the catalog changes.
          final currency = all.last.currency;
          final points = all
              .where((point) => point.currency == currency)
              .toList();
          String price(int value) =>
              formatWatchedPrice(value, currency, l10n.localeName);
          final theme = Theme.of(context);
          final date = DateFormat.yMMMd(l10n.localeName);
          final low = points
              .map((point) => point.priceMinor)
              .reduce((a, b) => a < b ? a : b);
          final high = points
              .map((point) => point.priceMinor)
              .reduce((a, b) => a > b ? a : b);
          return SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    product.offer.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    price(points.last.priceMinor),
                    style: theme.textTheme.headlineSmall,
                  ),
                  Text(
                    l10n.favoriteLastObserved,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  if (points.length > 1) ...[
                    Text(price(high), style: theme.textTheme.bodySmall),
                    SizedBox(
                      height: 120,
                      child: CustomPaint(
                        painter: _PricePlot(points, theme.colorScheme.primary),
                      ),
                    ),
                    Text(price(low), style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            date.format(points.first.observedAt.toLocal()),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            date.format(points.last.observedAt.toLocal()),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                  ],
                  for (final point in points.reversed.take(8))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              date.format(point.observedAt.toLocal()),
                            ),
                          ),
                          Text(price(point.priceMinor)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.favoriteHistoryHint,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
      ],
    ),
  );
}

/// Draw only observed price changes, with positions proportional to dates.
class _PricePlot extends CustomPainter {
  const _PricePlot(this.points, this.color);
  final List<FavoritePricePoint> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final minPrice = points
        .map((p) => p.priceMinor)
        .reduce((a, b) => a < b ? a : b);
    final maxPrice = points
        .map((p) => p.priceMinor)
        .reduce((a, b) => a > b ? a : b);
    final range = maxPrice == minPrice ? 1 : maxPrice - minPrice;
    final start = points.first.observedAt.millisecondsSinceEpoch;
    final duration = points.last.observedAt.millisecondsSinceEpoch - start;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    for (var index = 0; index < points.length; index++) {
      final point = points[index];
      final x = duration == 0
          ? index / (points.length - 1) * size.width
          : (point.observedAt.millisecondsSinceEpoch - start) /
                duration *
                size.width;
      final y = maxPrice == minPrice
          ? size.height / 2
          : 4.0 + (maxPrice - point.priceMinor) / range * (size.height - 8);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PricePlot oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
