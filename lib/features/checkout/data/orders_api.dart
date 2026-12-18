import '../../../core/network/api_client.dart';
import 'models/order.dart';
import 'models/shurjopay_checkout.dart';

abstract class OrdersApi {
  /// FR-306: `POST /orders/checkout` (auth, password-changed) -- wallet
  /// only, 202. Never send `is_buy_for_user`/`beneficiary_*`/
  /// `auto_create_user` (merchant-only -> 403, API.md §6).
  ///
  /// FR-F06b: [days] buys a Day Pass row for that many days (1-365); the
  /// server re-prices it (API.md section 6). Null = the row as listed.
  Future<Order> checkout(
      {required String productId, String? discountCode, int? days});

  /// FR-307: `POST /payments/shurjopay/order-initiate` (auth,
  /// password-changed), always with `mobile: true` (API.md §6) -- the app
  /// opens `checkout_url` in an in-app WebView rather than the web's
  /// desktop-flow URL.
  Future<ShurjoPayCheckout> initiateShurjoPay(
      {required String productId, String? discountCode, int? days});

  /// `GET /orders/{id}` (auth).
  Future<Order> getOrder(String orderId);
}

class OrdersApiImpl implements OrdersApi {
  OrdersApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<Order> checkout(
      {required String productId, String? discountCode, int? days}) async {
    final response = await _client.post(
      '/orders/checkout',
      data: {
        'product_id': productId,
        'payment_method': 'WALLET',
        'discount_code': discountCode,
        if (days != null) 'days': days,
      },
      // FR-G09: the wallet is debited before this answers.
      receiveTimeout: apiMoneyReceiveTimeout,
    );
    return Order.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<ShurjoPayCheckout> initiateShurjoPay(
      {required String productId, String? discountCode, int? days}) async {
    final response =
        await _client.post('/payments/shurjopay/order-initiate', data: {
      'product_id': productId,
      'payment_method': 'SHURJOPAY',
      'discount_code': discountCode,
      'mobile': true,
      if (days != null) 'days': days,
    });
    return ShurjoPayCheckout.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Order> getOrder(String orderId) async {
    final response = await _client.get('/orders/$orderId');
    return Order.fromJson(response as Map<String, dynamic>);
  }
}
