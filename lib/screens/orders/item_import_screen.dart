import 'package:lucide_icons/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../widgets/export_menu.dart';

import '../../core/responsive.dart';
import '../../modules/item_import/item_import_spreadsheet.dart';
import '../../services/catalog_import_service.dart';

class ItemImportScreen extends StatefulWidget {
  const ItemImportScreen({super.key, required this.target, this.database});
  final ItemImportTarget target;
  final FirebaseFirestore? database;
  @override
  State<ItemImportScreen> createState() => _ItemImportScreenState();
}

class _ItemImportScreenState extends State<ItemImportScreen> {
  List<ImportItem> items = [];
  String? fileName, error, result;
  bool busy = false;

  Future<void> chooseFile() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true,
      );
      if (picked == null || !mounted) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null) throw StateError('Unable to read the selected file.');
      final parsed = ItemImportSpreadsheet.parse(bytes, widget.target);
      setState(() {
        items = parsed;
        fileName = file.name;
        error = null;
        result = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          items = [];
          fileName = null;
          error = 'Could not read the file: $e';
          result = null;
        });
      }
    }
  }

  Future<void> importItems() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Import ${widget.target.label} items?'),
        content: Text(
          'Add ${items.length} items from $fileName. Existing items will not be overwritten.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
      result = null;
    });
    try {
      final outcome = await CatalogImportService(
        widget.database ?? FirebaseFirestore.instance,
      ).importItems(widget.target, items);
      if (mounted) {
        setState(() {
          result =
              '${outcome.added} items added. ${outcome.existing} matching items already existed.';
          items = [];
          fileName = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Import failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Import ${widget.target.label} items')),
    body: ResponsiveContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ExportMenu(
                  label: 'Download template',
                  enabled: !busy,
                  onSelected: (format) async {
                    try {
                      await ItemImportSpreadsheet.downloadTemplate(
                        widget.target,
                        format: format,
                      );
                    } catch (e) {
                      if (mounted) {
                        setState(
                          () => error = 'Could not download the template: $e',
                        );
                      }
                    }
                  },
                ),
                FilledButton.tonalIcon(
                  onPressed: busy ? null : chooseFile,
                  icon: const Icon(LucideIcons.fileUp),
                  label: const Text('Choose Excel file'),
                ),
              ],
            ),
          ),
          if (fileName != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '$fileName | ${items.length} items',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          if (result != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(result!)),
          if (busy) const LinearProgressIndicator(),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('No file selected.'))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) => ListTile(
                      dense: true,
                      title: Text(items[i].name),
                      subtitle: Text(
                        '${items[i].category}${items[i].pasarSupplier == null ? '' : ' | ${items[i].pasarSupplier}'}',
                      ),
                      trailing: Text(items[i].unit),
                    ),
                  ),
          ),
          if (items.isNotEmpty)
            SafeArea(
              top: false,
              minimum: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: busy ? null : importItems,
                icon: const Icon(LucideIcons.listChecks),
                label: Text('Import ${items.length} items'),
              ),
            ),
        ],
      ),
    ),
  );
}
