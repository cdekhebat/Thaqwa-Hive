import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';

import '../../core/app_theme.dart';
import '../../models/app_user.dart';
import '../../models/daily_transaction.dart';
import '../../services/daily_transaction_service.dart';
import 'daily_transaction_submitted_screen.dart';

const _shiftNames = ['Morning', 'Afternoon', 'Night'];

class DailyTransactionScreen extends StatefulWidget {
  const DailyTransactionScreen({
    super.key,
    required this.user,
    required this.service,
  });

  final AppUser user;
  final DailyTransactionService service;

  @override
  State<DailyTransactionScreen> createState() => _DailyTransactionScreenState();
}

class _DailyTransactionScreenState extends State<DailyTransactionScreen>
    with SingleTickerProviderStateMixin {
  final date = TextEditingController();
  final dailyNotes = TextEditingController();
  final denominations = <int, TextEditingController>{
    100: TextEditingController(),
    50: TextEditingController(),
    20: TextEditingController(),
    10: TextEditingController(),
    5: TextEditingController(),
    1: TextEditingController(),
  };
  late final Map<String, _ShiftFields> shifts;
  bool saving = false;
  bool loading = true;
  String? loadError;
  int stage = 0;
  bool submitted = false;
  late final TabController tabs;

  @override
  void initState() {
    super.initState();
    date.text = DateTime.now().toIso8601String().substring(0, 10);
    shifts = {for (final name in _shiftNames) name: _ShiftFields()};
    tabs = TabController(length: 4, vsync: this);
    _loadDraft();
  }

  @override
  void dispose() {
    tabs.dispose();
    date.dispose();
    dailyNotes.dispose();
    for (final controller in denominations.values) {
      controller.dispose();
    }
    for (final shift in shifts.values) {
      shift.dispose();
    }
    super.dispose();
  }

  double _total(double Function(_ShiftFields fields) value) =>
      shifts.values.fold(0, (total, fields) => total + value(fields));

  double get denominationTotal => denominations.entries.fold(
    0,
    (total, entry) => total + (entry.key * _num(entry.value)),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Daily Report'),
        bottom: TabBar(
          controller: tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Morning'),
            Tab(text: 'Afternoon'),
            Tab(text: 'Night'),
            Tab(text: 'Total'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              key: const Key('daily-date-field'),
              controller: date,
              readOnly: true,
              onTap: saving || loading ? null : _chooseDate,
              decoration: const InputDecoration(
                labelText: 'Report date',
                prefixIcon: Icon(LucideIcons.calendarDays),
              ),
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : loadError != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Could not load the report: $loadError'),
                        TextButton(
                          onPressed: _loadDraft,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : TabBarView(
                    controller: tabs,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final name in _shiftNames) _shiftPage(name),
                      _totalPage(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _shiftPage(String name) {
    final fields = shifts[name]!;
    final index = _shiftNames.indexOf(name);
    if (index > stage)
      return _lockedPage('Confirm ${_shiftNames[stage]} first.');
    final confirmed = index < stage;
    return ListView(
      key: PageStorageKey(name),
      padding: const EdgeInsets.all(16),
      children: [
        _shiftHeader(name, fields),
        const SizedBox(height: 12),
        if (confirmed) ...[
          const ListTile(
            leading: Icon(LucideIcons.checkCircle),
            title: Text('Shift confirmed'),
            subtitle: Text('This shift is saved and read-only.'),
          ),
          const SizedBox(height: 8),
        ],
        ExcludeFocus(
          excluding: confirmed || submitted || saving,
          child: AbsorbPointer(
            absorbing: confirmed || submitted || saving,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _section('Sales and cash', [
                  _moneyField(fields.purchase, 'Purchase'),
                  _moneyField(fields.cashInHand, 'Cash in hand'),
                  _moneyField(fields.salesInclusiveTax, 'Sales inclusive tax'),
                  _moneyField(fields.salesExclusiveTax, 'Sales exclusive tax'),
                  _moneyField(fields.serviceTax, 'Service tax'),
                  _moneyField(fields.cigarettesSold, 'Cigarette sales'),
                ]),
                const SizedBox(height: 12),
                _section('Expenses', [
                  for (final expense in fields.expenses)
                    _expenseRow(fields, expense),
                  TextButton.icon(
                    onPressed: saving
                        ? null
                        : () => setState(
                            () => fields.expenses.add(_ExpenseFields()),
                          ),
                    icon: const Icon(LucideIcons.plus),
                    label: const Text('Add expense'),
                  ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: fields.notes,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(labelText: '$name shift notes'),
                ),
              ],
            ),
          ),
        ),
        if (!confirmed && !submitted) ...[
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: saving ? null : () => _confirmShift(index),
            icon: const Icon(LucideIcons.checkCircle),
            label: Text(saving ? 'Saving...' : 'Confirm $name Shift'),
          ),
        ],
      ],
    );
  }

  Widget _shiftHeader(String name, _ShiftFields fields) {
    return Container(
      key: name == 'Morning' ? const Key('daily-summary-card') : null,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.green,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.user.branchId} / $name',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Sales',
                  style: TextStyle(color: Color(0xFFF0DDD0), fontSize: 12),
                ),
                Text(
                  'RM ${_num(fields.salesInclusiveTax).toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
          ),
          const Icon(LucideIcons.clock, color: Colors.white),
        ],
      ),
    );
  }

  Widget _totalPage() {
    if (stage < 3)
      return _lockedPage('Confirm all three shifts to review the daily total.');
    final sales = _total((fields) => _num(fields.salesInclusiveTax));
    final purchases = _total((fields) => _num(fields.purchase));
    final expenses = _total((fields) => fields.expenseTotal);
    return ListView(
      key: const PageStorageKey('Total'),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.green,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              _totalRow('Daily sales', sales),
              _totalRow('Purchases', purchases),
              _totalRow('Expenses', expenses),
              _totalRow(
                'Cigarette sales',
                _total((fields) => _num(fields.cigarettesSold)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _section('Shift summary', [
          for (final name in _shiftNames)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(name),
              subtitle: Text(
                'Cash RM ${_num(shifts[name]!.cashInHand).toStringAsFixed(2)}',
              ),
              trailing: Text(
                'RM ${_num(shifts[name]!.salesInclusiveTax).toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        _section('Closing cash denomination', [
          for (final entry in denominations.entries)
            _numberField(entry.value, 'RM ${entry.key} notes'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Denomination total'),
            trailing: Text(
              'RM ${denominationTotal.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: dailyNotes,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Daily notes'),
        ),
        const SizedBox(height: 20),
        if (submitted)
          const ListTile(
            leading: Icon(LucideIcons.checkCircle),
            title: Text('Daily report submitted'),
          )
        else
          ElevatedButton.icon(
            onPressed: saving ? null : _save,
            icon: const Icon(LucideIcons.checkCircle),
            label: Text(saving ? 'Saving...' : 'Submit Daily Report'),
          ),
      ],
    );
  }

  Widget _lockedPage(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, textAlign: TextAlign.center),
    ),
  );

  Future<void> _loadDraft() async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final data = await widget.service.loadDraft(widget.user, date.text);
      if (!mounted) return;
      final saved = Map<String, dynamic>.from(data?['shifts'] ?? {});
      for (final name in _shiftNames) {
        shifts[name]!.load(Map<String, dynamic>.from(saved[name] ?? {}));
      }
      setState(() {
        stage = (data?['stage'] as num?)?.toInt() ?? 0;
        submitted = data?['status'] == 'submitted';
        loading = false;
      });
      tabs.index = stage.clamp(0, 3);
    } catch (error) {
      if (mounted)
        setState(() {
          loadError = '$error';
          loading = false;
        });
    }
  }

  Future<void> _chooseDate() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(date.text) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (chosen == null || !mounted) return;
    final next = chosen.toIso8601String().substring(0, 10);
    if (next == date.text) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change report date?'),
        content: const Text(
          'Unconfirmed entries on this date will be discarded. Confirmed shifts remain saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Change date'),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;
    date.text = next;
    dailyNotes.clear();
    for (final controller in denominations.values) {
      controller.clear();
    }
    await _loadDraft();
  }

  Future<void> _confirmShift(int index) async {
    final fields = shifts[_shiftNames[index]]!;
    final invalid = fields.numericControllers.any(
      (c) =>
          c.text.trim().isNotEmpty &&
          (double.tryParse(c.text) == null ||
              !double.parse(c.text).isFinite ||
              double.parse(c.text) < 0),
    );
    final incomplete = fields.expenses.any(
      (e) => e.description.text.trim().isEmpty || e.amount.text.trim().isEmpty,
    );
    if (invalid || incomplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter non-negative amounts and complete every expense row.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Confirm ${_shiftNames[index]} shift?'),
        content: const Text(
          'The shift will be saved and cannot be edited after confirmation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => saving = true);
    try {
      await widget.service.confirmShift(
        widget.user,
        date.text,
        index,
        fields.toMap(),
      );
      if (!mounted) return;
      setState(() => stage = index + 1);
      tabs.animateTo(stage);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not confirm shift: $error')),
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _totalRow(String label, double value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Colors.white)),
          ),
          Text(
            'RM ${value.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _expenseRow(_ShiftFields shift, _ExpenseFields expense) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: expense.description,
            decoration: const InputDecoration(labelText: 'Description'),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 100, child: _moneyField(expense.amount, 'Amount')),
        IconButton(
          tooltip: 'Remove expense',
          onPressed: saving
              ? null
              : () => setState(() {
                  shift.expenses.remove(expense);
                  expense.dispose();
                }),
          icon: const Icon(LucideIcons.trash2),
        ),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _moneyField(TextEditingController controller, String label) =>
      _field(controller, label, prefix: 'RM');

  Widget _numberField(TextEditingController controller, String label) =>
      _field(controller, label);

  Widget _field(
    TextEditingController controller,
    String label, {
    String? prefix,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefix == null ? null : '$prefix ',
      ),
    );
  }

  Future<void> _save() async {
    final parsedDate = DateTime.tryParse(date.text.trim());
    final numeric = [
      ...denominations.values,
      for (final shift in shifts.values) ...shift.numericControllers,
    ];
    final incompleteExpense = shifts.values.any(
      (shift) => shift.expenses.any(
        (expense) =>
            expense.description.text.trim().isEmpty ||
            expense.amount.text.trim().isEmpty,
      ),
    );
    final invalidNumber = numeric.any(
      (controller) =>
          controller.text.trim().isNotEmpty &&
          (double.tryParse(controller.text) == null ||
              !double.parse(controller.text).isFinite ||
              double.parse(controller.text) < 0),
    );
    if (parsedDate == null ||
        parsedDate.toIso8601String().substring(0, 10) != date.text.trim() ||
        invalidNumber ||
        incompleteExpense) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid date, non-negative amounts, and complete every expense row.',
          ),
        ),
      );
      return;
    }
    setState(() => saving = true);
    try {
      final payload = <String, dynamic>{
        'date': date.text.trim(),
        'shifts': {
          for (final entry in shifts.entries) entry.key: entry.value.toMap(),
        },
        'purchase': _total((fields) => _num(fields.purchase)),
        'cash_in_hand': _total((fields) => _num(fields.cashInHand)),
        'total_sales': _total((fields) => _num(fields.salesInclusiveTax)),
        'sales_inclusive_tax': _total(
          (fields) => _num(fields.salesInclusiveTax),
        ),
        'sales_exclusive_tax': _total(
          (fields) => _num(fields.salesExclusiveTax),
        ),
        'service_tax': _total((fields) => _num(fields.serviceTax)),
        'cigarettes_sold': _total((fields) => _num(fields.cigarettesSold)),
        'expense_total': _total((fields) => fields.expenseTotal),
        'denomination_total': denominationTotal,
        'denominations': {
          for (final entry in denominations.entries)
            'rm_${entry.key}': _num(entry.value),
        },
        'notes': dailyNotes.text.trim(),
      };
      final id = await widget.service.save(widget.user, payload);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          settings: rememberedPage('sv_daily_review', {'id': id}),
          builder: (_) => DailyTransactionSubmittedScreen(
            transaction: DailyTransaction.fromMap(id, {
              ...payload,
              'branch_id': widget.user.branchId,
            }),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save: $error')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  double _num(TextEditingController controller) =>
      double.tryParse(controller.text.trim()) ?? 0;
}

class _ShiftFields {
  final purchase = TextEditingController();
  final cashInHand = TextEditingController();
  final salesInclusiveTax = TextEditingController();
  final salesExclusiveTax = TextEditingController();
  final serviceTax = TextEditingController();
  final cigarettesSold = TextEditingController();
  final notes = TextEditingController();
  final expenses = <_ExpenseFields>[];

  void load(Map<String, dynamic> data) {
    void put(TextEditingController c, String key) =>
        c.text = data[key]?.toString() ?? '';
    put(purchase, 'purchase');
    put(cashInHand, 'cash_in_hand');
    put(salesInclusiveTax, 'sales_inclusive_tax');
    put(salesExclusiveTax, 'sales_exclusive_tax');
    put(serviceTax, 'service_tax');
    put(cigarettesSold, 'cigarettes_sold');
    put(notes, 'notes');
    for (final expense in expenses) {
      expense.dispose();
    }
    expenses.clear();
    for (final value in (data['expenses'] as List? ?? [])) {
      final entry = Map<String, dynamic>.from(value as Map);
      final expense = _ExpenseFields();
      expense.description.text = '${entry['description'] ?? ''}';
      expense.amount.text = '${entry['amount'] ?? ''}';
      expenses.add(expense);
    }
  }

  List<TextEditingController> get numericControllers => [
    purchase,
    cashInHand,
    salesInclusiveTax,
    salesExclusiveTax,
    serviceTax,
    cigarettesSold,
    ...expenses.map((expense) => expense.amount),
  ];

  double get expenseTotal => expenses.fold(
    0,
    (total, expense) =>
        total + (double.tryParse(expense.amount.text.trim()) ?? 0),
  );

  Map<String, dynamic> toMap() => {
    'purchase': _value(purchase),
    'cash_in_hand': _value(cashInHand),
    'total_sales': _value(salesInclusiveTax),
    'sales_inclusive_tax': _value(salesInclusiveTax),
    'sales_exclusive_tax': _value(salesExclusiveTax),
    'service_tax': _value(serviceTax),
    'cigarettes_sold': _value(cigarettesSold),
    'expense_total': expenseTotal,
    'expenses': [
      for (final expense in expenses)
        {
          'description': expense.description.text.trim(),
          'amount': _value(expense.amount),
        },
    ],
    'notes': notes.text.trim(),
  };

  double _value(TextEditingController controller) =>
      double.tryParse(controller.text.trim()) ?? 0;

  void dispose() {
    for (final controller in [
      purchase,
      cashInHand,
      salesInclusiveTax,
      salesExclusiveTax,
      serviceTax,
      cigarettesSold,
      notes,
    ]) {
      controller.dispose();
    }
    for (final expense in expenses) {
      expense.dispose();
    }
  }
}

class _ExpenseFields {
  final description = TextEditingController();
  final amount = TextEditingController();

  void dispose() {
    description.dispose();
    amount.dispose();
  }
}
