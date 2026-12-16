import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

enum ReservationAction { reserve, purchase, undoPurchase, cancel }

/// A missing reservation object means the server has not granted access.
/// The widget never tries to reconstruct a hidden reservation locally.
class ReservationControls extends StatelessWidget {
  const ReservationControls({
    super.key,
    required this.reservation,
    required this.busy,
    required this.onAction,
  });

  final Map<String, dynamic> reservation;
  final bool busy;
  final ValueChanged<ReservationAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final state = reservation['state'];
    final isMine = reservation['is_mine'] == true;

    if (state == 'available') {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: busy ? null : () => onAction(ReservationAction.reserve),
            icon: const Icon(Icons.card_giftcard_outlined),
            label: Text(l10n.reservationReserve),
          ),
        ),
      );
    }

    if (state != 'reserved' && state != 'purchased') {
      return const SizedBox.shrink();
    }

    final purchased = state == 'purchased';
    final String label;
    if (isMine) {
      label = purchased ? l10n.reservationBoughtByMe : l10n.reservationMine;
    } else {
      label = purchased ? l10n.reservationBought : l10n.reservationTaken;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  purchased ? Icons.check_circle_outline : Icons.lock_outline,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(label)),
              ],
            ),
          ),
          if (isMine) ...[
            const SizedBox(height: 12),
            if (purchased)
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => onAction(ReservationAction.undoPurchase),
                child: Text(l10n.reservationUndoPurchase),
              )
            else ...[
              FilledButton(
                onPressed: busy
                    ? null
                    : () => onAction(ReservationAction.purchase),
                child: Text(l10n.reservationMarkPurchased),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy
                    ? null
                    : () => onAction(ReservationAction.cancel),
                child: Text(l10n.reservationCancel),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
