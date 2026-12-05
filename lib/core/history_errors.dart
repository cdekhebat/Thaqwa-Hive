import 'package:cloud_firestore/cloud_firestore.dart';

String historyErrorMessage(Object? error) => switch (error) {
  FirebaseException(code: 'permission-denied') =>
    'History access was denied. Ask the owner to check your branch access.',
  FirebaseException(code: 'unavailable') =>
    'History is temporarily unavailable. Check your connection and retry.',
  FirebaseException(code: 'failed-precondition') =>
    'Recent history is not ready. Retry shortly or open all records.',
  _ => 'Could not load history. Please retry.',
};
