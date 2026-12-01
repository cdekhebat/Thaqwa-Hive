import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';

enum ExportFormat { excel, pdf }

class ExportMenu extends StatelessWidget {
  const ExportMenu({
    super.key,
    required this.onSelected,
    this.enabled = true,
    this.label,
  });

  final ValueChanged<ExportFormat> onSelected;
  final bool enabled;
  final String? label;

  @override
  Widget build(BuildContext context) {
    Future<void> chooseFormat() async {
      final format = await showModalBottomSheet<ExportFormat>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Download as',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(LucideIcons.table),
                title: const Text('Download Excel'),
                subtitle: const Text('Editable spreadsheet (.xlsx)'),
                onTap: () => Navigator.pop(context, ExportFormat.excel),
              ),
              ListTile(
                leading: const Icon(LucideIcons.fileText),
                title: const Text('Download PDF'),
                subtitle: const Text('Printable document (.pdf)'),
                onTap: () => Navigator.pop(context, ExportFormat.pdf),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (format != null && context.mounted) onSelected(format);
    }

    if (label == null) {
      return IconButton(
        tooltip: 'Download',
        onPressed: enabled ? chooseFormat : null,
        icon: const Icon(LucideIcons.download),
      );
    }
    return InkWell(
      onTap: enabled ? chooseFormat : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outline),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.download,
              size: 18,
              color: enabled
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).disabledColor,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label!,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: enabled
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).disabledColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
