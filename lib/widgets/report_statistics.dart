import 'dart:math' as math;
import 'package:flutter/material.dart';

class StatisticValue {
  const StatisticValue(this.label, this.value, this.unit);
  final String label;
  final double value;
  final String unit;
}

class ReportStatistics extends StatefulWidget {
  const ReportStatistics({
    super.key,
    required this.title,
    required this.values,
  });
  final String title;
  final List<StatisticValue> values;
  @override
  State<ReportStatistics> createState() => _ReportStatisticsState();
}

class _ReportStatisticsState extends State<ReportStatistics> {
  String? unit;
  @override
  Widget build(BuildContext context) {
    final units = widget.values.map((v) => v.unit).toSet().toList()..sort();
    final selected = units.contains(unit)
        ? unit!
        : (units.isEmpty ? '' : units.first);
    final values = widget.values.where((v) => v.unit == selected).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final max = values.fold<double>(0, (m, v) => math.max(m, v.value.abs()));
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (units.length > 1)
              DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: [
                  for (final u in units)
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: (v) => setState(() => unit = v),
              ),
            Flexible(
              child: values.isEmpty
                  ? const Text('No data for this selection.')
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: values.length,
                      itemBuilder: (context, index) {
                        final v = values[index];
                        final amount = v.value
                            .toStringAsFixed(3)
                            .replaceFirst(RegExp(r'\.?0+$'), '');
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      v.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('$amount ${v.unit}'),
                                ],
                              ),
                              const SizedBox(height: 5),
                              LinearProgressIndicator(
                                value: max == 0 ? 0 : v.value.abs() / max,
                                minHeight: 8,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
