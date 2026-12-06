import 'shared_order.dart';
import 'shared_product.dart';
import 'support_attachment.dart';

/// A message in `GET /support/tickets/{id}`'s `messages[]` (API.md section
/// 12): `author` is already the display string ("You"/"Support"), no
/// client-side guessing needed.
class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.body,
    required this.isStaff,
    required this.author,
    required this.createdAt,
    required this.attachments,
    this.authorAvatarUrl,
    this.messageType = 'TEXT',
    this.sharedOrder,
    this.sharedProduct,
    this.senderType = 'CUSTOMER',
    this.sharedProducts = const [],
  });

  final String id;
  final String body;
  final bool isStaff;
  final String author;
  final DateTime createdAt;
  final List<SupportAttachment> attachments;

  /// `CUSTOMER`|`STAFF`|`AI` (API.md section 12, FR-C906) -- defaults to
  /// `CUSTOMER` for messages sent before the AI assistant shipped, same
  /// pattern as [messageType]. An AI message has `is_staff: false` but
  /// still renders on the support side -- never derive "is this a support
  /// message" from [isStaff] alone, check [senderType] too.
  final String senderType;

  /// `null` for messages sent before the real-time chat feature shipped
  /// (API.md section 12) or when the author has no avatar set.
  final String? authorAvatarUrl;

  /// `TEXT`|`ORDER_SHARE`|`PRODUCT_SHARE` (API.md section 12) -- always
  /// explicit, never inferred from whether [sharedOrder]/[sharedProduct]
  /// is non-null (e.g. a deleted shared order leaves this as
  /// `ORDER_SHARE` with a null [sharedOrder] -- still a share message,
  /// just with nothing left to link to).
  final String messageType;
  final SharedOrder? sharedOrder;
  final SharedProduct? sharedProduct;

  /// FR-C907: `message_type: "PRODUCT_LIST"` only (AI, for now) -- one
  /// message, several package cards, in display order. `[]` on every
  /// other message type.
  final List<SharedProduct> sharedProducts;

  factory SupportMessage.fromJson(Map<String, dynamic> json) => SupportMessage(
        id: json['id'] as String,
        body: json['body'] as String,
        isStaff: json['is_staff'] as bool,
        author: json['author'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        attachments: [
          for (final a in (json['attachments'] as List? ?? const []))
            SupportAttachment.fromJson(a as Map<String, dynamic>),
        ],
        authorAvatarUrl: json['author_avatar_url'] as String?,
        messageType: json['message_type'] as String? ?? 'TEXT',
        sharedOrder: json['shared_order'] == null
            ? null
            : SharedOrder.fromJson(
                json['shared_order'] as Map<String, dynamic>),
        sharedProduct: json['shared_product'] == null
            ? null
            : SharedProduct.fromJson(
                json['shared_product'] as Map<String, dynamic>),
        senderType: json['sender_type'] as String? ?? 'CUSTOMER',
        sharedProducts: [
          for (final p in (json['shared_products'] as List? ?? const []))
            SharedProduct.fromJson(p as Map<String, dynamic>),
        ],
      );
}
