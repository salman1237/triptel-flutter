/// FR-106: a guest's in-progress purchase, persisted before sending them to
/// login/register/Google, so checkout can resume afterward. Only the id is
/// kept for the product (not the whole [Product] object) since it must
/// survive an app restart and a re-fetch (`GET /catalog/products/{id}`)
/// also catches a product that's since gone inactive.
class PendingPurchase {
  const PendingPurchase({
    required this.productId,
    required this.countryName,
    this.discountCode,
    this.dayPassDays,
  });

  final String productId;
  final String countryName;
  final String? discountCode;

  /// FR-F06b: a Day Pass chosen for a custom number of days; re-quoted on
  /// resume (the price is never stored).
  final int? dayPassDays;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'countryName': countryName,
        if (discountCode != null) 'discountCode': discountCode,
        if (dayPassDays != null) 'dayPassDays': dayPassDays,
      };

  factory PendingPurchase.fromJson(Map<String, dynamic> json) =>
      PendingPurchase(
        productId: json['productId'] as String,
        countryName: json['countryName'] as String,
        discountCode: json['discountCode'] as String?,
        dayPassDays: json['dayPassDays'] as int?,
      );
}
