import 'package:flutter/material.dart';

import '../models/marketing_models.dart';
import 'marketing_photo_widgets.dart';
import 'ui/ui.dart';

/// One record row in a marketing list.
///
/// Carried over from the standalone "All farms" / "All dealers" screens when
/// those merged into the hub tabs, so the hub landing and the old lists cannot
/// drift apart visually.
class MarketingPartyRow extends StatelessWidget {
  const MarketingPartyRow({
    super.key,
    required this.party,
    required this.statusColor,
    this.onTap,
  });

  final Party party;

  /// Colour of the status pill, resolved by the caller so a single
  /// status-colour map lives on the screen instead of in every row.
  final Color statusColor;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              if (marketingPhotoUrls(party.attachments).isNotEmpty)
                MarketingThumb(
                  attachments: party.attachments,
                  size: 48,
                )
              else
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: (party.isFarm ? AppColors.accent : AppColors.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    party.isFarm
                        ? Icons.agriculture_outlined
                        : Icons.storefront_outlined,
                    color:
                        party.isFarm ? AppColors.accent : AppColors.primary,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      party.displayName,
                      style: AppType.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        party.partyType,
                        if (party.phone != null) party.phone!,
                        if (party.marketName != null) party.marketName!,
                      ].join(' · '),
                      style: AppType.micro.copyWith(color: AppColors.inkMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  party.status ?? '—',
                  style: AppType.micro.copyWith(
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One market row in a marketing list. Verbatim the row the "All markets"
/// screen drew, now used by the Markets hub tab.
class MarketingMarketRow extends StatelessWidget {
  const MarketingMarketRow({
    super.key,
    required this.market,
    this.onTap,
  });

  final Market market;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final loc = market.locationLine;
    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (marketingPhotoUrls(market.attachments).isNotEmpty) ...[
                    MarketingThumb(
                      attachments: market.attachments,
                      size: 56,
                      radius: 16,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      market.displayName,
                      style:
                          AppType.h3.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              if (loc.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  loc,
                  style: AppType.meta.copyWith(color: AppColors.inkMuted),
                ),
              ],
              if (market.status != null) ...[
                const SizedBox(height: 6),
                Text(
                  market.status!,
                  style: AppType.micro.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.info,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
