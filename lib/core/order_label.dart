import 'package:cloud_firestore/cloud_firestore.dart';

String orderTimeLabel(Object? value) {
  final date = switch (value) {
    Timestamp timestamp => timestamp.toDate().toLocal(),
    DateTime date => date.toLocal(),
    _ => null,
  };
  if (date == null) return '';
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String orderDetails(Iterable<String> parts) =>
    parts.where((part) => part.trim().isNotEmpty).join(' | ');
