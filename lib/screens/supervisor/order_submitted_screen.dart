import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../models/cart_line.dart';

class OrderSubmittedScreen extends StatelessWidget {
  const OrderSubmittedScreen({
    super.key,
    required this.orderId,
    required this.lines,
  });

  final String orderId;
  final List<CartLine> lines;

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<CartLine>>{};
    for (final line in lines) {
      grouped.putIfAbsent(line.item.supplier, () => []).add(line);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Order Submitted')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.green,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Purchase Request Created',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${lines.length} items submitted for review',
                  style: const TextStyle(color: Color(0xFFF0DDD0)),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final entry in grouped.entries) ...[
            Text(
              entry.key.toUpperCase(),
              style: const TextStyle(
                color: AppColors.green,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            _SupplierTable(lines: entry.value),
            const SizedBox(height: 14),
          ],
          ElevatedButton(
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            child: const Text('Back to Dashboard'),
          ),
        ],
      ),
    );
  }
}

class _SupplierTable extends StatelessWidget {
  const _SupplierTable({required this.lines});

  final List<CartLine> lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          const _TableHeader(),
          for (var i = 0; i < lines.length; i++)
            _TableLine(index: i + 1, line: lines[i]),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 11,
      fontWeight: FontWeight.w900,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          SizedBox(width: 30, child: Text('NO', style: style)),
          Expanded(flex: 3, child: Text('ITEM', style: style)),
          Expanded(child: Text('UNIT', style: style)),
          Expanded(
            child: Text('QTY', textAlign: TextAlign.right, style: style),
          ),
        ],
      ),
    );
  }
}

class _TableLine extends StatelessWidget {
  const _TableLine({required this.index, required this.line});

  final int index;
  final CartLine line;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          SizedBox(width: 30, child: Text('$index')),
          Expanded(flex: 3, child: Text(line.item.name)),
          Expanded(child: Text(line.item.unit)),
          Expanded(
            child: Text(
              '${line.qty}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
