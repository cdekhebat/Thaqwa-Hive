import 'package:flutter/material.dart';

Future<String?> askChangeReason(BuildContext context) {
  final form = GlobalKey<FormState>();
  var reason = '';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Reason for changes'),
      content: Form(
        key: form,
        child: TextFormField(
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Reason'),
          onChanged: (value) => reason = value,
          validator: (_) => reason.trim().isEmpty ? 'Enter a reason.' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, reason.trim());
            }
          },
          child: const Text('Save reason'),
        ),
      ],
    ),
  );
}
