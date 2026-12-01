import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';

import '../../models/app_user.dart';
import '../../models/daily_transaction.dart';
import '../../services/daily_transaction_service.dart';
import 'daily_transaction_submitted_screen.dart';

class DailyTransactionHistoryScreen extends StatelessWidget {
  const DailyTransactionHistoryScreen({
    super.key,
    required this.user,
    required this.service,
  });

  final AppUser user;
  final DailyTransactionService service;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Daily History'),
      ),
      body: StreamBuilder<List<DailyTransaction>>(
        stream: service.branchTransactions(user.branchId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _MessageBox(
              text: 'Unable to load records: ${snapshot.error}',
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final transactions = snapshot.data ?? [];
          if (transactions.isEmpty) {
            return const _MessageBox(text: 'No daily transactions yet.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: transactions.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final transaction = transactions[index];
              return _TransactionRow(
                transaction: transaction,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      settings: rememberedPage('sv_daily_review', {
                        'id': transaction.id,
                      }),
                      builder: (_) => DailyTransactionSubmittedScreen(
                        transaction: transaction,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.transaction, required this.onTap});

  final DailyTransaction transaction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                LucideIcons.banknote,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.date,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    Text(
                      'Sales RM ${transaction.totalSales.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
