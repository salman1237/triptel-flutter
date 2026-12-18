import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/install/url_launcher_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../support/presentation/contact_buttons.dart';
import '../application/adapter_order_form.dart';
import '../data/adapter_order_api.dart';

/// FR-G07: a phone without eSIM can still use Triptel with the Triptel eSIM
/// adapter (a removable eSIM card for the SIM slot). This screen explains
/// it and takes the order: in-app (backend FR-A01 stores it, shows it in
/// the web admin and emails the team), on the website, or by WhatsApp /
/// call / email. No price is shown -- none exists in the system; the team
/// confirms price and delivery by phone.
class AdapterOrderScreen extends ConsumerStatefulWidget {
  const AdapterOrderScreen({super.key});

  @override
  ConsumerState<AdapterOrderScreen> createState() => _AdapterOrderScreenState();
}

class _AdapterOrderScreenState extends ConsumerState<AdapterOrderScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  int _quantity = 1;
  Map<String, String> _errors = const {};
  bool _sending = false;
  String? _sendError;
  String? _orderNo;
  bool _prefilled = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// A signed-in customer starts with their own details filled in.
  void _prefillFromAccount() {
    if (_prefilled) return;
    final signedIn =
        ref.read(authNotifierProvider).valueOrNull is AuthAuthenticated;
    if (!signedIn) return;
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    _prefilled = true;
    if (_name.text.isEmpty) _name.text = user.fullName ?? '';
    if (_phone.text.isEmpty) _phone.text = user.phone ?? '';
    if (_email.text.isEmpty) _email.text = user.email;
  }

  Future<void> _submit() async {
    final errors = validateAdapterOrder(
      fullName: _name.text,
      phone: _phone.text,
      email: _email.text,
      address: _address.text,
      quantity: _quantity,
    );
    setState(() {
      _errors = errors;
      _sendError = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _sending = true);
    try {
      final orderNo = await ref.read(adapterOrderApiProvider).placeOrder(
            AdapterOrderRequest(
              fullName: _name.text.trim(),
              phone: _phone.text.trim(),
              email: _email.text.trim().isEmpty ? null : _email.text.trim(),
              address: _address.text.trim(),
              quantity: _quantity,
              note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            ),
          );
      if (mounted) setState(() => _orderNo = orderNo);
    } on ApiException catch (e) {
      if (mounted) setState(() => _sendError = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only a signed-in customer has an account to prefill from (a guest
    // would just 401 on /auth/me).
    if (ref.watch(authNotifierProvider).valueOrNull is AuthAuthenticated) {
      ref.listen(currentUserProvider, (_, __) => _prefillFromAccount());
      _prefillFromAccount();
    }
    final orderNo = _orderNo;

    return TriptelScaffold(
      key: const ValueKey('adapter-order-screen'),
      appBar: AppBar(title: const Text('eSIM adapter')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const _Hero(),
          const SizedBox(height: 12),
          // FR-G08: the client's adapter how-to video.
          PillButton(
            key: const ValueKey('adapter-order-watch'),
            label: 'Watch how it works',
            variant: PillButtonVariant.secondary,
            leading: const Icon(Icons.play_circle_outline_rounded,
                size: 20, color: AppColors.primary),
            onPressed: () => context.push('/support/tutorials/adapter'),
          ),
          const SizedBox(height: 20),
          if (orderNo != null)
            _Placed(orderNo: orderNo, phone: _phone.text.trim())
          else
            _form(),
          const SizedBox(height: 24),
          Text('Or order another way', style: AppTypography.headline()),
          const SizedBox(height: 12),
          PillButton(
            key: const ValueKey('adapter-order-website'),
            label: 'Order on website',
            variant: PillButtonVariant.secondary,
            leading: const Icon(Icons.language_rounded,
                size: 20, color: AppColors.primary),
            onPressed: () => ref.read(urlLauncherProvider)(websiteAdapterUrl()),
          ),
          const SizedBox(height: 12),
          const ContactButtonsRow(
            whatsappText: adapterOrderMessage,
            emailSubject: 'eSIM adapter order',
            emailBody: adapterOrderMessage,
          ),
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }

  Widget _form() {
    InputDecoration deco(String label, String key, {String? hint}) =>
        InputDecoration(
            labelText: label, hintText: hint, errorText: _errors[key]);
    return Column(
      key: const ValueKey('adapter-order-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Order an adapter', style: AppTypography.headline()),
        const SizedBox(height: 4),
        Text("We'll call you to confirm the price and delivery.",
            style: AppTypography.body(color: AppColors.inkMuted)),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('adapter-order-name'),
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: deco('Full name', 'name'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('adapter-order-phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          decoration: deco('Phone', 'phone', hint: '+8801XXXXXXXXX'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('adapter-order-email'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          decoration: deco('Email (optional)', 'email'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('adapter-order-address'),
          controller: _address,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: deco('Delivery address', 'address'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Text('Quantity', style: AppTypography.label())),
            IconButton(
              key: const ValueKey('adapter-order-qty-minus'),
              tooltip: 'One fewer',
              onPressed:
                  _quantity > 1 ? () => setState(() => _quantity--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$_quantity',
                key: const ValueKey('adapter-order-qty'),
                style: AppTypography.title()),
            IconButton(
              key: const ValueKey('adapter-order-qty-plus'),
              tooltip: 'One more',
              onPressed:
                  _quantity < 10 ? () => setState(() => _quantity++) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('adapter-order-note'),
          controller: _note,
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          decoration: deco('Note (optional)', 'note'),
        ),
        if (_sendError != null) ...[
          const SizedBox(height: 12),
          Text(_sendError!,
              key: const ValueKey('adapter-order-error'),
              style: AppTypography.body(color: AppColors.danger)),
        ],
        const SizedBox(height: 16),
        PillButton(
          key: const ValueKey('adapter-order-submit'),
          label: _sending ? 'Placing order…' : 'Place order',
          onPressed: _sending ? null : _submit,
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.lilac50, AppColors.surface],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('No eSIM on your phone?\nUse the Triptel adapter.',
                    style: AppTypography.title()),
              ),
              const SpotIllustration(
                icon: Icons.sim_card_rounded,
                secondaryIcon: Icons.flight_takeoff_rounded,
                size: 84,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "The Triptel eSIM adapter is a removable eSIM card. Put it in your "
            "phone's SIM slot, install your Triptel eSIM on it with the app, "
            'and travel connected.',
            style: AppTypography.body(color: AppColors.inkMuted),
          ),
          const SizedBox(height: 12),
          for (final line in const [
            'Works in phones without eSIM',
            'Install Triptel eSIMs with the app',
            'We call to confirm price and delivery',
          ])
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 18, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(child: Text(line, style: AppTypography.body())),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Placed extends StatelessWidget {
  const _Placed({required this.orderNo, required this.phone});

  final String orderNo;
  final String phone;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('adapter-order-placed'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          const Icon(Icons.check_circle_rounded,
              size: 48, color: AppColors.success),
          const SizedBox(height: 8),
          Text('Order placed', style: AppTypography.title()),
          const SizedBox(height: 4),
          Text(orderNo,
              style: AppTypography.headline(color: AppColors.successInk)),
          const SizedBox(height: 8),
          Text(
            'Thanks! Our team will call you on $phone to confirm the price '
            'and delivery.',
            textAlign: TextAlign.center,
            style: AppTypography.body(color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }
}
