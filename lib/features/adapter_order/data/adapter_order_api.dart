import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../bootstrap/application/bootstrap_providers.dart';

/// FR-G07: what the customer fills in. Sent as-is to `POST /adapter-orders`
/// (backend FR-A01, docs/API.md section 17).
class AdapterOrderRequest {
  const AdapterOrderRequest({
    required this.fullName,
    required this.phone,
    required this.address,
    required this.quantity,
    this.email,
    this.note,
  });

  final String fullName;
  final String phone;
  final String address;
  final int quantity;
  final String? email;
  final String? note;

  Map<String, dynamic> toJson() => {
        'full_name': fullName,
        'phone': phone,
        'email': email,
        'address': address,
        'quantity': quantity,
        'note': note,
        'source': 'APP',
      };
}

abstract class AdapterOrderApi {
  /// Returns the new order's number (`ADP-XXXXXX`). Signed in or not: the
  /// shared [ApiClient] adds the token when there is one, which links the
  /// order to the account and gets the customer a confirmation email.
  Future<String> placeOrder(AdapterOrderRequest request);
}

class AdapterOrderApiImpl implements AdapterOrderApi {
  AdapterOrderApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<String> placeOrder(AdapterOrderRequest request) async {
    final response =
        await _client.post('/adapter-orders', data: request.toJson());
    return (response as Map<String, dynamic>)['order_no'] as String;
  }
}

final adapterOrderApiProvider = Provider<AdapterOrderApi>(
    (ref) => AdapterOrderApiImpl(ref.watch(apiClientProvider)));
