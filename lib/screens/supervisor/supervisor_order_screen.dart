import 'package:lucide_icons/lucide_icons.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/page_restore_observer.dart';

import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/app_user.dart';
import '../../models/cart_line.dart';
import '../../models/item.dart';
import '../../services/item_service.dart';
import '../../services/order_service.dart';
import 'order_submitted_screen.dart';

class SupervisorOrderScreen extends StatefulWidget {
  const SupervisorOrderScreen({
    super.key,
    required this.user,
    required this.itemService,
    required this.orderService,
  });

  final AppUser user;
  final ItemService itemService;
  final OrderService orderService;

  @override
  State<SupervisorOrderScreen> createState() => _SupervisorOrderScreenState();
}

class _SupervisorOrderScreenState extends State<SupervisorOrderScreen> {
  final search = TextEditingController();
  final cart = <String, CartLine>{};
  final suppliers = const ['Pasar', 'Balaji', 'Admin Store'];
  List<Item> items = [];
  StreamSubscription<List<Item>>? catalog;
  bool loading = true;
  String? catalogError;
  List<Item>? _cachedItems;
  String? _cachedFilter;
  List<Item> _cachedMatches = [];

  @override
  void initState() {
    super.initState();
    _listenToCatalog();
  }

  void _listenToCatalog() {
    catalog?.cancel();
    loading = true;
    catalogError = null;
    catalog = widget.itemService
        .activeItemsForBranch(widget.user.branchId)
        .listen(
          (value) {
            if (!mounted) return;
            setState(() {
              items = value;
              loading = false;
              catalogError = null;
            });
          },
          onError: (Object error) {
            if (mounted) {
              setState(() {
                loading = false;
                catalogError = switch (error) {
                  FirebaseException(code: 'permission-denied') =>
                    'Inventory access was denied. Ask the owner to check your branch assignment. (permission-denied)',
                  FirebaseException(code: 'unavailable') =>
                    'The inventory service is temporarily unavailable. Check your connection. (unavailable)',
                  FirebaseException(:final code) =>
                    'Could not load inventory. Firebase error: $code',
                  StateError() => error.message.toString(),
                  _ =>
                    'Could not load inventory. Please retry or sign in again.',
                };
              });
            }
          },
        );
  }

  String activeSupplier = 'Pasar';
  bool showCart = false;
  bool submitting = false;
  late final requestId = widget.orderService.newOrderId();

  @override
  void dispose() {
    catalog?.cancel();
    search.dispose();
    super.dispose();
  }

  List<Item> get filteredItems {
    final query = search.text.trim().toLowerCase();
    final key = '$activeSupplier\u0000$query';
    if (identical(_cachedItems, items) && _cachedFilter == key) {
      return _cachedMatches;
    }
    _cachedItems = items;
    _cachedFilter = key;
    _cachedMatches = items.where((item) {
      final matchesSupplier = item.supplier == activeSupplier;
      final matchesSearch =
          query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query);
      return matchesSupplier && matchesSearch;
    }).toList();
    return _cachedMatches;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Create Branch Order'),
      ),
      body: SafeArea(
        child: ResponsiveContent(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    _supplierTabs(),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(LucideIcons.package),
                            label: const Text('Inventory'),
                            onPressed: () => setState(() => showCart = false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(LucideIcons.shoppingCart),
                            label: Text('Cart ${cart.length}'),
                            onPressed: () => setState(() => showCart = true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Search item or category',
                        prefixIcon: Icon(LucideIcons.search),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onHorizontalDragEnd: (details) {
                    if ((details.primaryVelocity ?? 0).abs() > 150) {
                      setState(() => showCart = !showCart);
                    }
                  },
                  child: showCart ? _cartList() : _inventoryList(),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        showCart
                            ? '${cart.length} item types selected'
                            : 'Open cart to review and submit',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (showCart)
                      SizedBox(
                        width: 150,
                        child: ElevatedButton(
                          onPressed: cart.isEmpty || submitting
                              ? null
                              : _submit,
                          child: Text(submitting ? 'Sending...' : 'Submit'),
                        ),
                      )
                    else
                      SizedBox(
                        width: 150,
                        child: OutlinedButton.icon(
                          icon: const Icon(LucideIcons.shoppingCart),
                          label: Text('Cart ${cart.length}'),
                          onPressed: () => setState(() => showCart = true),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inventoryList() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (catalogError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(catalogError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => setState(_listenToCatalog),
                icon: const Icon(LucideIcons.refreshCw),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final visibleItems = filteredItems;
    if (visibleItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            search.text.trim().isEmpty
                ? 'No $activeSupplier items yet.'
                : 'No matching $activeSupplier item found.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      itemCount: visibleItems.length,
      itemBuilder: (context, index) {
        final item = visibleItems[index];
        final qty = cart[item.id]?.qty ?? 0;
        final showHeader =
            index == 0 || visibleItems[index - 1].category != item.category;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showHeader)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 5),
                child: Text(
                  item.category.toUpperCase(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            _InventoryRow(
              key: ValueKey('inventory-${item.id}'),
              item: item,
              qty: qty,
              onQuantityChanged: (value) => _setQuantity(item, value),
              onMinus: qty == 0
                  ? null
                  : () => setState(() {
                      final line = cart[item.id];
                      if (line == null) return;
                      line.qty = (line.qty - 1).clamp(0, double.infinity);
                      if (line.qty <= 0) cart.remove(item.id);
                    }),
              onAdd: () => setState(() {
                cart.update(item.id, (line) {
                  line.qty += 1;
                  return line;
                }, ifAbsent: () => CartLine(item: item));
              }),
            ),
          ],
        );
      },
    );
  }

  Widget _supplierTabs() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final supplier in suppliers)
          Expanded(
            child: _BookmarkTab(
              label: supplier,
              selected: activeSupplier == supplier && !showCart,
              count: cart.values
                  .where((line) => line.item.supplier == supplier)
                  .length,
              onTap: () => setState(() {
                activeSupplier = supplier;
                showCart = false;
              }),
            ),
          ),
      ],
    );
  }

  Widget _cartList() {
    if (cart.isEmpty) {
      return const Center(child: Text('No items added yet.'));
    }
    final lines = cart.values.toList()
      ..sort((a, b) => a.item.name.compareTo(b.item.name));
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        return _CartRow(
          key: ValueKey('cart-${line.item.id}'),
          line: line,
          onQuantityChanged: (value) => _setQuantity(line.item, value),
          onMinus: () => setState(() {
            line.qty = (line.qty - 1).clamp(0, double.infinity);
            if (line.qty <= 0) cart.remove(line.item.id);
          }),
          onPlus: () => setState(() => line.qty += 1),
        );
      },
    );
  }

  void _setQuantity(Item item, double quantity) {
    setState(() {
      if (quantity == 0) {
        cart.remove(item.id);
      } else {
        cart.update(
          item.id,
          (line) => line..qty = quantity,
          ifAbsent: () => CartLine(item: item, qty: quantity),
        );
      }
    });
  }

  Future<void> _submit() async {
    if (submitting) return;
    setState(() => submitting = true);
    try {
      final lines = cart.values
          .map((line) => CartLine(item: line.item, qty: line.qty))
          .toList();
      final orderId = await widget.orderService.submitSupervisorOrder(
        widget.user,
        lines,
        requestId: requestId,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          settings: rememberedPage('sv_submitted', {'id': orderId}),
          builder: (_) => OrderSubmittedScreen(orderId: orderId, lines: lines),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not submit order: $e')));
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }
}

class _BookmarkTab extends StatelessWidget {
  const _BookmarkTab({
    required this.label,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: selected
            ? Theme.of(context).colorScheme.surface
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor,
            width: selected ? 1.4 : 1,
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(10, selected ? 12 : 9, 10, 9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.green
                          : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : Theme.of(context).colorScheme.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InventoryRow extends StatelessWidget {
  const _InventoryRow({
    super.key,
    required this.item,
    required this.qty,
    required this.onMinus,
    required this.onAdd,
    required this.onQuantityChanged,
  });

  final Item item;
  final double qty;
  final VoidCallback? onMinus;
  final VoidCallback onAdd;
  final ValueChanged<double> onQuantityChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${item.unit} | ${item.supplier}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onMinus,
            icon: Icon(
              LucideIcons.minusCircle,
              color: qty == 0
                  ? Theme.of(context).dividerColor
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
          _QuantityInput(
            value: qty,
            itemName: item.name,
            onChanged: onQuantityChanged,
          ),
          IconButton(
            onPressed: onAdd,
            icon: Icon(
              LucideIcons.plusCircle,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    super.key,
    required this.line,
    required this.onMinus,
    required this.onPlus,
    required this.onQuantityChanged,
  });

  final CartLine line;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final ValueChanged<double> onQuantityChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.item.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${line.item.category} | ${line.item.unit}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onMinus,
            icon: const Icon(LucideIcons.minusCircle),
          ),
          _QuantityInput(
            value: line.qty,
            itemName: line.item.name,
            onChanged: onQuantityChanged,
          ),
          IconButton(
            onPressed: onPlus,
            icon: Icon(
              LucideIcons.plusCircle,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuantityInput extends StatefulWidget {
  const _QuantityInput({
    required this.value,
    required this.itemName,
    required this.onChanged,
  });
  final double value;
  final String itemName;
  final ValueChanged<double> onChanged;

  @override
  State<_QuantityInput> createState() => _QuantityInputState();
}

class _QuantityInputState extends State<_QuantityInput> {
  late final TextEditingController controller;
  final focus = FocusNode();

  String display(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: display(widget.value));
    focus.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (focus.hasFocus) return;
    final value = double.tryParse(controller.text);
    if (value != null && value.isFinite && value >= 0) {
      if (value != widget.value) widget.onChanged(value);
      controller.text = display(value);
    } else {
      controller.text = display(widget.value);
    }
  }

  @override
  void didUpdateWidget(covariant _QuantityInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !focus.hasFocus) {
      controller.text = display(widget.value);
    }
  }

  @override
  void dispose() {
    focus.removeListener(_focusChanged);
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 66,
    child: TextField(
      key: Key('order-quantity-${widget.itemName}'),
      controller: controller,
      focusNode: focus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
      ],
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w800),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        labelText: 'Qty',
        semanticCounterText: widget.itemName,
      ),
      onChanged: (text) {
        final value = double.tryParse(text);
        if (value != null && value.isFinite && value > 0) {
          widget.onChanged(value);
        }
      },
      onTapOutside: (_) => focus.unfocus(),
      onSubmitted: (_) => focus.unfocus(),
    ),
  );
}
