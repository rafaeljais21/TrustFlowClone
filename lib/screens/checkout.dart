import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../services.dart';
import '../data/repository.dart';
import '../state/shop_cubit.dart';
import '../theme.dart';
import '../widgets.dart';
import 'map.dart';
import 'order_detail.dart';

/// Screen 5: cart and checkout through PayPal sandbox.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const _deliveryFee = 15.0;

  FulfilmentChoice _fulfilment = const FulfilmentChoice.pickup();
  String _method = 'paypal';
  bool _paying = false;

  Future<void> _changeFulfilment() async {
    final choice = await Navigator.of(context)
        .push<FulfilmentChoice>(MaterialPageRoute(builder: (_) => MapScreen(initial: _fulfilment)));
    if (choice != null) setState(() => _fulfilment = choice);
  }

  Future<void> _pay(double total) async {
    final shop = context.read<ShopCubit>();
    final cart = shop.state.cart;
    final fee = _fulfilment.delivery ? _deliveryFee : 0.0;
    setState(() => _paying = true);

    String? reference;
    ShopOrder? serverOrder;
    if (_method == 'paypal') {
      final PaymentResult result;
      try {
        result = await paymentService.payForCart(context: context, items: cart, deliveryFee: fee);
      } on AppException catch (e) {
        if (mounted) {
          setState(() => _paying = false);
          showSnack(context, e.message);
        }
        return;
      } catch (_) {
        if (mounted) {
          setState(() => _paying = false);
          showSnack(context, 'Could not connect to PayPal. Nothing was charged.');
        }
        return;
      }
      if (!mounted) return;
      if (!result.success) {
        setState(() => _paying = false);
        showSnack(
          context,
          result.cancelled
              ? 'PayPal checkout cancelled. Nothing was charged.'
              : 'PayPal payment did not go through. Nothing was charged.',
        );
        return;
      }
      reference = result.reference;
      serverOrder = result.order;
    }

    final ShopOrder order;
    if (serverOrder != null) {
      shop.acceptServerOrder(serverOrder, clearCart: true);
      order = serverOrder;
    } else {
      try {
        order = await shop.placeOrder(deliveryFee: fee, paymentRef: reference);
      } on AppException catch (e) {
        if (mounted) {
          setState(() => _paying = false);
          showSnack(context, e.message);
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() => _paying = false);
    final navigator = Navigator.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary, size: 40),
        title: Text(
          order.paid
              ? 'Payment confirmed'
              : order.paymentRef != null
              ? 'Payment sent'
              : 'Order placed',
        ),
        content: Text(
          order.paid
              ? 'Order #${order.id} is paid (${order.paymentRef}) and verified. Your e-receipt is ready.'
              : order.paymentRef != null
              ? 'Order #${order.id} is placed and your payment (${order.paymentRef}) is on its way. '
                    'The shop confirms it in its PayPal account, then issues your e-receipt.'
              : 'Order #${order.id} is placed. Pay at the shop when you collect it.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              navigator.pop();
            },
            child: const Text('Done'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => OrderDetailScreen(orderId: order.id)));
            },
            child: const Text('Track this order'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cart = context.select<ShopCubit, List<CartItem>>((c) => c.state.cart);
    final subtotal = cart.fold<double>(0, (s, i) => s + i.total);
    final fee = _fulfilment.delivery ? _deliveryFee : 0.0;
    final total = subtotal + fee;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Checkout', 'Bayar'))),
      body: cart.isEmpty
          ? EmptyState(
              icon: Icons.shopping_cart,
              title: context.tr('Your cart is empty', 'Troli anda kosong'),
              message: 'Add items from the Shop tab first.',
              action: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to shop')),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const NoticeBar(
                      text: 'PayPal Sandbox mode. No real money is charged.',
                      tone: Tone.warning,
                      icon: Icons.shield,
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(context.tr('Order summary', 'Ringkasan pesanan'), style: t.textTheme.titleMedium),
                            const SizedBox(height: 8),
                            for (var i = 0; i < cart.length; i++)
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('${cart[i].name} × ${cart[i].qty}', style: t.textTheme.bodyLarge),
                                        if (cart[i].spec.isNotEmpty) Text(cart[i].spec, style: t.textTheme.bodySmall),
                                      ],
                                    ),
                                  ),
                                  Text(rm(cart[i].total)),
                                  IconButton(
                                    tooltip: 'Remove ${cart[i].name}',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => context.read<ShopCubit>().removeFromCart(i),
                                  ),
                                ],
                              ),
                            const Divider(height: 20),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: _changeFulfilment,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _fulfilment.delivery ? 'Delivery' : 'Pickup (no delivery fee)',
                                            style: t.textTheme.bodyLarge,
                                          ),
                                          Text(_fulfilment.address, style: t.textTheme.bodySmall),
                                        ],
                                      ),
                                    ),
                                    Text(rm(fee)),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Change',
                                      style: TextStyle(color: t.colorScheme.primary, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 20),
                            Row(
                              children: [
                                Text('Total', style: t.textTheme.titleMedium),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      rm(total),
                                      style: t.textTheme.headlineSmall?.copyWith(
                                        color: t.colorScheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      header: true,
                      child: Text(context.tr('Payment method', 'Kaedah bayaran'), style: t.textTheme.titleMedium),
                    ),
                    const SizedBox(height: 8),
                    RadioGroup<String>(
                      groupValue: _method,
                      onChanged: (v) => setState(() => _method = v ?? _method),
                      child: Column(
                        children: [
                          _MethodTile(
                            value: 'paypal',
                            selected: _method == 'paypal',
                            title: 'PayPal',
                            subtitle: 'Pay securely with your PayPal sandbox account',
                          ),
                          const SizedBox(height: 8),
                          _MethodTile(
                            value: 'shop',
                            selected: _method == 'shop',
                            title: 'Pay at shop',
                            subtitle: 'Cash or QR at the counter, AI-checked',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 528),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.lock, size: 16, color: t.colorScheme.onSurfaceVariant),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Payment handled by PayPal. Keys never stored in the app.',
                                style: t.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          style: _method == 'paypal'
                              ? FilledButton.styleFrom(
                                  backgroundColor: kPayPalYellow,
                                  foregroundColor: Colors.black,
                                  minimumSize: const Size.fromHeight(52),
                                )
                              : FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                          onPressed: _paying ? null : () => _pay(total),
                          icon: _paying
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.credit_card),
                          label: Text(
                            _paying
                                ? 'Connecting to PayPal sandbox…'
                                : _method == 'paypal'
                                ? 'Pay ${rm(total)} with PayPal'
                                : 'Place order, pay at shop',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({required this.value, required this.selected, required this.title, required this.subtitle});

  final String value;
  final bool selected;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return RadioListTile<String>(
      value: value,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      tileColor: selected ? s.primaryContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? s.primary : s.outlineVariant),
      ),
    );
  }
}
