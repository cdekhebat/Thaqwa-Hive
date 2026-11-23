import 'package:flutter/material.dart';

import '../core/app_theme.dart';

class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    final (background, foreground) = switch (normalized) {
      'pending' => (const Color(0xFFFFF3CD), const Color(0xFF755600)),
      'verified' => (AppColors.paleGreen, AppColors.green),
      'assigned' => (const Color(0xFFE7F0FA), const Color(0xFF245A8D)),
      'collected' => (const Color(0xFFEDE8F6), const Color(0xFF59467A)),
      'completed' => (const Color(0xFFE3F3ED), const Color(0xFF126143)),
      'cancelled' => (const Color(0xFFF3E7E7), const Color(0xFF8A3333)),
      _ => (const Color(0xFFEEF1EE), AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        normalized.toUpperCase(),
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class OrderSectionLabel extends StatelessWidget {
  const OrderSectionLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        color: AppColors.green,
        fontSize: 12,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class OrderListRow extends StatelessWidget {
  const OrderListRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.status,
    this.trailing,
    this.onTap,
    this.icon = Icons.inventory_2_outlined,
  });

  final String title;
  final String subtitle;
  final String? status;
  final Widget? trailing;
  final VoidCallback? onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.line),
      borderRadius: BorderRadius.circular(8),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: AppColors.green, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (status != null) OrderStatusChip(status: status!),
            ?trailing,
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ],
        ),
      ),
    ),
  );
}

class OrderHeaderPanel extends StatelessWidget {
  const OrderHeaderPanel({
    super.key,
    required this.title,
    required this.subtitle,
    required this.status,
  });

  final String title;
  final String subtitle;
  final String status;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.green,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        const Icon(Icons.inventory_2_outlined, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFFD7F1E2), fontSize: 12),
              ),
            ],
          ),
        ),
        OrderStatusChip(status: status),
      ],
    ),
  );
}
