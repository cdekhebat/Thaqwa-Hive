# Thaqwa Hive Flutter

Cross-platform Flutter version of Thaqwa Hive using Firebase Auth and
Firestore. The same Dart codebase runs on Android and the web.

Open this folder in Android Studio:

```text
C:\Users\User\Documents\Codex\2026-05-23\files-mentioned-by-the-user-description\ThaqwaHiveFlutter
```

## Firebase

- Android package: `com.thaqwa.hive`
- Firebase config: `android/app/google-services.json`
- Firebase web config: `lib/firebase_options.dart`
- Uses Firebase Auth and Firestore only
- Does not use Firebase Storage

Use the Firestore rules in this Flutter project:

```text
firebase\firestore.rules
```

## Code Structure

```text
lib/
  main.dart
  core/
    app_theme.dart
    measurement_units.dart
    responsive.dart
  models/
    app_user.dart
    cart_line.dart
    driver_manifest.dart
    item.dart
  services/
    auth_service.dart
    driver_workflow_service.dart
    item_service.dart
    order_service.dart
    workflow_service.dart
  screens/
    auth/
      login_screen.dart
    home/
      auth_gate.dart
      role_router.dart
    owner/
      owner_dashboard.dart
    supervisor/
      daily_transaction_screen.dart
      order_history_screen.dart
      order_submitted_screen.dart
      supervisor_dashboard.dart
      supervisor_order_screen.dart
    orders/
      operations_dashboard.dart
      order_workspace_screen.dart
      monthly_review_screen.dart
    driver/
      driver_operations_screen.dart
  modules/
    excel_export/
      excel_export_service.dart
      README.md
    inventory/
      README.md
    orders/
      README.md
  widgets/
    app_shell.dart
```

## Where To Change Things

- Login/signup UI: `lib/screens/auth/login_screen.dart`
- Role routing after login: `lib/screens/home/role_router.dart`
- Supervisor pages: `lib/screens/supervisor/`
- Owner/admin pages: `lib/screens/owner/`
- Firebase login/profile logic: `lib/services/auth_service.dart`
- Firestore item logic: `lib/services/item_service.dart`
- Firestore order logic: `lib/services/order_service.dart`
- Data models: `lib/models/`
- Excel/CSV export logic: `lib/modules/excel_export/`
- Inventory rules/category logic: `lib/modules/inventory/`
- Order/cart business rules: `lib/modules/orders/`

## Current Migrated Features

- Green TikTok-style login/signup page
- Admin bootstrap: `cdekhebat@gmail.com` becomes `Owner`
- Owner item management with category, unit, supplier
- Seed starter items
- Supervisor dashboard
- Compact inventory-style supervisor ordering
- Items grouped by category for sorting
- Tap `+` to add items
- Cart tab for adjusting quantities
- Submit orders to Firestore
- Purchase-request-style order submitted summary
- Supervisor order history
- Supervisor daily transaction input form based on the Excel reference files

## Order Workflow

1. The Supervisor creates and submits a branch order. They can correct it only
   while it is still pending.
2. The Purchase Manager verifies or rejects the order, can edit item quantity
   and unit at any later status, can add or explicitly exclude items with a
   reason, and assigns verified orders to a Driver.
3. PM edits keep the existing order status and are marked as edited by PM. The
   Supervisor can view those changes but cannot reopen or edit the order.
4. The Driver purchase screen keeps every branch quantity on its own row under
   Pasar, Balaji, or Admin Store. Purchased and delivered quantities can exceed
   the earlier value and can use a newly selected unit.
5. Delivery remains separated by branch so the Driver can check and confirm one
   branch at a time.

The PM monthly review is organized by month, then branch, with supplier tabs
for Pasar, Balaji, and Admin Store. Each supplier tab shows item totals for the
selected branch followed by its individual orders. Totals are never combined
across branches.

## Notifications

- SV, PM, Owner, and Driver screens include a Firestore-backed notification
  centre with unread badges and order links.
- Android registers an FCM device token and shows foreground notifications on
  the `operations_updates` channel.
- Web messaging uses `web/firebase-messaging-sw.js` and requires the Firebase
  Web Push public key at build time:

```powershell
flutter build web --release --dart-define=FCM_WEB_VAPID_KEY=YOUR_PUBLIC_KEY
```

- `functions/` contains Firestore triggers for submitted, edited, verified,
  rejected, assigned, purchased, delivered, cancelled, and problem-report
  events. The triggers create private notification records and send FCM push
  messages to registered devices.
- Deploying Cloud Functions generally requires a Firebase project on the Blaze
  plan. Do not place server credentials or private VAPID material in Dart or
  the web folder; only the Web Push public key is passed to the web build.

## Phone Startup Troubleshooting

If the app icon opens and then appears stuck:

1. Uninstall the old `Thaqwa Hive` app from the Android phone.
2. In Android Studio, open only this Flutter folder, not the old Java folder.
3. Run the app again.

The app now shows a Firebase/profile setup error after a timeout instead of staying on a spinner forever. If that appears, check:

- Firebase Auth Email/Password is enabled.
- Firestore Database exists.
- `firebase/firestore.rules` was pasted/deployed.
- The logged-in user has a matching document in `users/{uid}`.

## Build

```powershell
flutter analyze
flutter build apk --debug
flutter build web
```

Run the website locally:

```powershell
flutter run -d chrome
```

The web build is written to `build/web`. Deploy the tested rules, website, and
notification sender from this folder with:

```powershell
firebase deploy --only firestore:rules,hosting,functions --project thaqwahive-17f56
```

The live website is `https://thaqwahive-17f56.web.app`.

Debug APK:

```text
build\app\outputs\flutter-apk\app-debug.apk
```
