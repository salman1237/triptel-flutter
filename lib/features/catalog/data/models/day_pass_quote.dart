import '../../../../core/money/money.dart';

/// `GET /catalog/products/{id}/day-pass-quote?days=N` (API.md section 3,
/// backend FR-M02): a Day Pass priced for any 1-365 days. EUR, like every
/// price -- convert for display only. The app never computes this itself
/// (the supplier's bands make it non-monotonic: 29 days can cost more than
/// 30).
class DayPassQuote {
  const DayPassQuote({
    required this.productId,
    required this.days,
    required this.totalDataGb,
    required this.retailPrice,
  });

  final String productId;
  final int days;
  final double totalDataGb;
  final Money retailPrice;

  factory DayPassQuote.fromJson(Map<String, dynamic> json) => DayPassQuote(
        productId: json['product_id'] as String,
        days: json['days'] as int,
        totalDataGb: double.parse('${json['total_data_gb']}'),
        retailPrice: Money.parseEur('${json['retail_price']}'),
      );
}
