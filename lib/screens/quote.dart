import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../services.dart';
import '../state/app_cubit.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';
import 'checkout.dart';

/// Screen 4: Catalog and quote calculator with AI order intake.
class QuoteScreen extends StatefulWidget {
  const QuoteScreen({super.key});

  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  final _intake = TextEditingController(
    text: 'Bos, nak cetak 200 kad kahwin A6, kertas 300gsm, siap sebelum Khamis ye',
  );
  final _qty = TextEditingController(text: '100');
  final _paper = TextEditingController(text: '300gsm art card');
  final _deadline = TextEditingController();
  String _productId = 'p-wedding';
  bool _lamination = false;
  bool _parsing = false;
  int? _aiFilled;

  @override
  void dispose() {
    for (final c in [_intake, _qty, _paper, _deadline]) {
      c.dispose();
    }
    super.dispose();
  }

  void _openCheckout() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()));
  }

  Future<void> _fillWithAi() async {
    if (_intake.text.trim().isEmpty) return;
    setState(() => _parsing = true);
    final draft = await aiService.parseOrder(_intake.text);
    if (!mounted) return;
    setState(() {
      _parsing = false;
      _aiFilled = draft.filled;
      if (draft.productId != null) _productId = draft.productId!;
      if (draft.qty != null) _qty.text = '${draft.qty}';
      if (draft.paper != null) _paper.text = draft.paper!;
      if (draft.deadline != null) _deadline.text = draft.deadline!;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final products = context.select<ShopCubit, List<Product>>((c) => c.state.products);
    final cartCount = context.select<ShopCubit, int>((c) => c.state.cart.length);
    final pro = context.select<AppCubit, bool>((c) => c.state.proPlan);
    if (products.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('New quote', 'Sebut harga baru'))),
        body: const LoadingView(),
      );
    }
    final product = products.firstWhere((p) => p.id == _productId, orElse: () => products.first);
    final qty = int.tryParse(_qty.text) ?? 0;
    final lamCost = _lamination ? qty * kLaminationPerPiece : 0.0;
    final total = qty * product.unitPrice + lamCost;
    final valid = qty > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('New quote', 'Sebut harga baru')),
        actions: [
          IconButton(
            tooltip: 'Cart, $cartCount items',
            onPressed: _openCheckout,
            icon: Badge(
              isLabelVisible: cartCount > 0,
              // The tooltip already says the count; a screen reader would
              // otherwise read only the number.
              label: ExcludeSemantics(child: Text('$cartCount')),
              child: const Icon(Icons.shopping_cart),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // AI order intake
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_awesome, color: t.colorScheme.onPrimaryContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.tr('AI order intake', 'Pengambilan pesanan AI'),
                            style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.onPrimaryContainer),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _intake,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: context.tr('Pasted from WhatsApp', 'Ditampal dari WhatsApp'),
                        hintText: context.tr('Paste or type the order in BM or English', 'Tampal atau taip pesanan'),
                        filled: true,
                        fillColor: t.colorScheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _parsing ? null : _fillWithAi,
                      icon: _parsing
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.auto_awesome),
                      label: Text(
                        _parsing ? 'Reading order…' : context.tr('Fill form with AI', 'Isi borang dengan AI'),
                      ),
                    ),
                    if (_aiFilled != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            _aiFilled! > 0 ? Icons.check_circle : Icons.info,
                            size: 18,
                            color: _aiFilled! > 0 ? Theme.of(context).colorScheme.primary : t.colorScheme.error,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _aiFilled! > 0
                                  ? 'AI filled $_aiFilled fields. Please review before sending.'
                                  : 'AI could not find order details. Fill the form yourself.',
                              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onPrimaryContainer),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Semantics(header: true, child: Text(context.tr('Catalog', 'Katalog'), style: t.textTheme.titleMedium)),
              const SizedBox(height: 8),
              SizedBox(
                // Grows with the text size setting so the cards never clip.
                height: MediaQuery.textScalerOf(context).scale(54) + 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: products.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final p = products[i];
                    final selected = p.id == _productId;
                    return SizedBox(
                      width: 160,
                      child: Card(
                        color: selected ? t.colorScheme.secondaryContainer : null,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(() => _productId = p.id),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  p.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${rm(p.unitPrice)} / pc',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(_productId),
                initialValue: _productId,
                isExpanded: true,
                decoration: InputDecoration(labelText: context.tr('Product', 'Produk')),
                items: [
                  for (final p in products)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _productId = v ?? _productId),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qty,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.tr('Quantity', 'Kuantiti'),
                        errorText: valid ? null : 'Enter a quantity',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _paper,
                      decoration: InputDecoration(labelText: context.tr('Paper', 'Kertas')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _deadline,
                decoration: InputDecoration(
                  labelText: context.tr('Needed by', 'Diperlukan sebelum'),
                  prefixIcon: const Icon(Icons.event),
                ),
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Matte lamination (+${rm(kLaminationPerPiece)}/pc)'),
                value: _lamination,
                onChanged: (v) => setState(() => _lamination = v),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      KeyValueRow('$qty × ${rm(product.unitPrice)}', rm(qty * product.unitPrice)),
                      KeyValueRow('Lamination (matte)', rm(lamCost)),
                      const Divider(height: 20),
                      KeyValueRow(context.tr('Estimated total', 'Anggaran jumlah'), rm(total), bold: true, large: true),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ActionBuilder(
                      action: () async {
                        final o = await context.read<ShopCubit>().requestQuote(
                          productId: product.id,
                          qty: qty,
                          lamination: _lamination,
                        );
                        if (context.mounted) showSnack(context, 'Quote request #${o.id} sent to Kedai Cetak Maju.');
                      },
                      builder: (context, onPressed) => OutlinedButton(
                        onPressed: valid ? onPressed : null,
                        child: Text(context.tr('Request quote', 'Minta sebut harga')),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: !valid
                          ? null
                          : () {
                              final spec = [
                                _paper.text,
                                if (_lamination) 'matte',
                              ].where((s) => s.isNotEmpty).join(' · ');
                              context.read<ShopCubit>().addToCart(
                                CartItem(
                                  productId: product.id,
                                  name: product.name,
                                  spec: spec,
                                  qty: qty,
                                  unitPrice: product.unitPrice,
                                  lamination: _lamination,
                                ),
                              );
                              showSnack(
                                context,
                                'Added to cart.',
                                action: SnackBarAction(label: 'Checkout', onPressed: _openCheckout),
                              );
                            },
                      icon: const Icon(Icons.add_shopping_cart),
                      label: Text(context.tr('Add to cart', 'Tambah ke troli')),
                    ),
                  ),
                ],
              ),
              if (!pro) ...[
                const SizedBox(height: 20),
                Semantics(
                  label: 'Sponsored banner',
                  child: Card(
                    color: toneColors(context, Tone.warning).bg,
                    child: ListTile(
                      textColor: toneColors(context, Tone.warning).fg,
                      iconColor: toneColors(context, Tone.warning).fg,
                      leading: const Icon(Icons.campaign),
                      title: const Text('Paper Supplies Sdn Bhd', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text('Sponsored · 10% off art card this month'),
                    ),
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
