import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';

/// Screen 10: Products, pricing and low-stock alert (owner).
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  bool _searching = false;
  String _query = '';

  Future<void> _edit([Product? product]) async {
    final result = await showDialog<Product>(
      context: context,
      builder: (_) => _ProductDialog(product: product),
    );
    if (result == null || !mounted) return;
    await runAction(
      context,
      () => context.read<ShopCubit>().saveProduct(result, isNew: product == null),
      done: product == null ? '${result.name} added.' : '${result.name} updated.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final all = context.select<ShopCubit, List<Product>>((c) => c.state.products);
    final loaded = context.select<ShopCubit, bool>((c) => c.state.productsLoaded);
    final products = all.where((p) => p.name.toLowerCase().contains(_query.toLowerCase())).toList();
    final low = all.where((p) => p.isLow).length;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search products', border: InputBorder.none),
                onChanged: (v) => setState(() => _query = v),
              )
            : Text(context.tr('Products', 'Produk')),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search products',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(context.tr('Add product', 'Tambah produk')),
      ),
      body: !loaded
          ? const LoadingView()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    if (low > 0) ...[
                      NoticeBar(
                        text: '$low item${low == 1 ? ' is' : 's are'} running low. Reorder from your vendor.',
                        tone: Tone.danger,
                        icon: Icons.warning,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (products.isEmpty) const EmptyState(icon: Icons.inventory_2, title: 'No products found'),
                    for (final p in products) ...[
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _edit(p),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.name,
                                            style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                          ),
                                          Text('${rm(p.unitPrice)} / pc', style: t.textTheme.bodySmall),
                                        ],
                                      ),
                                    ),
                                    p.isLow
                                        ? const StatusChip(label: 'Low stock', tone: Tone.danger, icon: Icons.warning)
                                        : const StatusChip(label: 'In stock', tone: Tone.success),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                // The bar is full at six times the reorder level.
                                ExcludeSemantics(
                                  child: LinearProgressIndicator(
                                    value: (p.stock / (p.reorderAt * 6)).clamp(0.02, 1.0),
                                    minHeight: 6,
                                    borderRadius: BorderRadius.circular(3),
                                    color: p.isLow ? const Color(0xFFB3261E) : t.colorScheme.primary,
                                    backgroundColor: t.colorScheme.surfaceContainerHighest,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  p.isLow
                                      ? '${count(p.stock)} ${p.stockUnit} left · reorder at ${count(p.reorderAt)}'
                                      : '${count(p.stock)} ${p.stockUnit} left',
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({this.product});

  final Product? product;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _price = TextEditingController(text: widget.product?.unitPrice.toStringAsFixed(2) ?? '');
  late final _stock = TextEditingController(text: '${widget.product?.stock ?? ''}');
  late final _reorder = TextEditingController(text: '${widget.product?.reorderAt ?? 100}');

  @override
  void dispose() {
    for (final c in [_name, _price, _stock, _reorder]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final p = widget.product;
    final name = _name.text.trim();
    final price = double.parse(_price.text);
    final stock = int.parse(_stock.text);
    final reorder = int.parse(_reorder.text);
    Navigator.pop(
      context,
      p == null
          ? Product(
              id: '', // the database assigns the id
              name: name,
              unitPrice: price,
              stock: stock,
              reorderAt: reorder,
            )
          : p.copyWith(name: name, unitPrice: price, stock: stock, reorderAt: reorder),
    );
  }

  @override
  Widget build(BuildContext context) {
    String? positiveNumber(String? v) => (double.tryParse(v ?? '') ?? -1) < 0 ? 'Enter a number' : null;
    String? wholeNumber(String? v) => (int.tryParse(v ?? '') ?? -1) < 0 ? 'Enter a whole number' : null;
    return AlertDialog(
      title: Text(widget.product == null ? 'Add product' : 'Edit product'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Price per piece (RM)'),
                validator: positiveNumber,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _stock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Stock'),
                validator: wholeNumber,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reorder,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Reorder when below'),
                validator: wholeNumber,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
