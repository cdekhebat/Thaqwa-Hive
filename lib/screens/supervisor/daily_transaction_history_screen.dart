import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/page_restore_observer.dart';
import '../../core/history_errors.dart';

import '../../models/app_user.dart';
import '../../models/daily_transaction.dart';
import '../../services/daily_transaction_service.dart';
import 'daily_transaction_submitted_screen.dart';

class DailyTransactionHistoryScreen extends StatefulWidget {
  const DailyTransactionHistoryScreen({
    super.key,
    required this.user,
    required this.service,
  });

  final AppUser user;
  final DailyTransactionService service;

  @override
  State<DailyTransactionHistoryScreen> createState() =>
      _DailyTransactionHistoryScreenState();
}

class _DailyTransactionHistoryScreenState
    extends State<DailyTransactionHistoryScreen> {
  final transactions = <DailyTransaction>[];
  DocumentSnapshot<Map<String, dynamic>>? cursor;
  bool loading = false, hasMore = false, legacy = false;
  Object? error;
  int generation = 0;
  late final Stream<List<DailyTransaction>> legacyTransactions;

  @override
  void initState() {
    super.initState();
    legacyTransactions = widget.service.branchTransactions(
      widget.user.branchId,
    );
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (loading && !reset) return;
    if (reset) generation++;
    final request = generation;
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        transactions.clear();
        cursor = null;
        hasMore = false;
      }
    });
    try {
      final page = await widget.service.branchTransactionPage(
        widget.user.branchId,
        after: cursor,
      );
      if (!mounted || generation != request) return;
      setState(() {
        transactions.addAll(page.items);
        cursor = page.cursor;
        hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted && generation == request) {
        if (transactions.isEmpty) {
          setState(() => error = e);
        } else {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(historyErrorMessage(e))));
        }
      }
    } finally {
      if (mounted && generation == request) setState(() => loading = false);
    }
  }

  Widget _list(List<DailyTransaction> data) {
    if (data.isEmpty && (!hasMore || legacy)) {
      return _MessageBox(
        text: legacy
            ? 'No daily transactions yet.'
            : 'No dated daily reports found.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: data.length + (!legacy && hasMore ? 1 : 0),
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index == data.length) {
          return OutlinedButton(
            onPressed: loading ? null : _load,
            child: Text(loading ? 'Loading...' : 'Load older reports'),
          );
        }
        final transaction = data[index];
        return _TransactionRow(
          transaction: transaction,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                settings: rememberedPage('sv_daily_review', {
                  'id': transaction.id,
                }),
                builder: (_) =>
                    DailyTransactionSubmittedScreen(transaction: transaction),
              ),
            );
          },
        );
      },
    );
  }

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
        actions: [
          if (!legacy)
            IconButton(
              tooltip: 'Refresh',
              onPressed: () => _load(reset: true),
              icon: const Icon(LucideIcons.refreshCw),
            ),
          PopupMenuButton<String>(
            tooltip: 'History options',
            onSelected: (value) {
              setState(() => legacy = value == 'legacy');
              if (!legacy) _load(reset: true);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'recent', child: Text('Recent reports')),
              PopupMenuItem(
                value: 'legacy',
                child: Text('All records, including undated'),
              ),
            ],
          ),
        ],
      ),
      body: legacy
          ? StreamBuilder<List<DailyTransaction>>(
              stream: legacyTransactions,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _MessageBox(
                    text: 'Unable to load records: ${snapshot.error}',
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        'All records, including undated reports. This view may be slower.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    Expanded(child: _list(snapshot.data ?? [])),
                  ],
                );
              },
            )
          : error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      historyErrorMessage(error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _load(reset: true),
                    child: const Text('Retry'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => legacy = true),
                    child: const Text('Open all records'),
                  ),
                ],
              ),
            )
          : loading && transactions.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    'Recent dated reports.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Expanded(child: _list(transactions)),
              ],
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
