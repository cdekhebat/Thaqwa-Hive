# ThaqwaHive demonstration build

## Before using this build

Publish `firestore.rules` from this Flutter project to Firebase project
`thaqwahive-17f56`. All three repository copies contain the same rules.
Rebuilding the APK does not publish Firebase rules.

The app now uses live inventory. Sign in as the owner and choose **Import Excel
catalog** to add missing catalog records. Existing inventory edits are preserved.
Balaji stays empty until the owner adds its items in Administration.

Staff register their own Firebase Authentication account. New accounts remain
inactive until the owner assigns a role, branch (for SV), and activates them under
Administration > users. Existing active accounts retain access. Branches can be
created and edited under Administration > branches.

## Demonstration sequence

1. Owner: prepare demo records. They are labelled `DEMO_BRANCH`, are created only
   when absent, and are excluded from sales/payment and purchase totals.
2. SV: search the live inventory, switch Pasar / Balaji / Admin Store, adjust
   quantities, review the cart, and submit.
3. SV: reopen history, adjust quantities or add an item, then save. Set a quantity
   to zero to remove it from the requested quantities. Pending orders can be cancelled.
4. PM: open the order, review requested quantities, enter approved quantities
   (zero rejects an item), and verify. A stale review cannot verify a newer revision.
5. SV: reopen the order and confirm editing is locked. PM may reopen it before
   driver assignment.
6. PM: open Purchase Totals for a date; export supplier-separated totals. Assign
   an active driver from a verified order.
7. Driver: open the assigned purchase checklist, review every supplier item as
   a separate branch row, and record the actual purchased quantity and unit.
   Actual amounts may exceed the PM-approved value. Delivery remains separated
   by branch, and the actual delivered quantity may also exceed the purchased
   value. Completed order review shows delivery discrepancies.
8. SV: submit a daily report with date, shift, sales, tax, cash denominations,
   cigarette shifts, expenses, and notes. Reopen from history and export Excel.
9. Owner: review orders, daily reports and payments.

Driver assignment is manual, per order. Automatic supplier-based driver schedules
and cross-branch dispatch batches are not implemented in this build.

## Export coverage

- Order workbook: Pasar, Balaji, Admin Store; requested, approved, collected and
  delivered quantities with units and categories.
- Daily workbook: daily totals, cash count formulas, cigarette shift totals,
  and itemized expense debit rows.
- Share/export uses the device share sheet. It needs no Firebase Storage.
- Workbooks use a clean reporting layout. They are not exact print-layout copies
  of the historical Admin Store ledger or original multi-branch daily workbook.
  Native Excel print preview and the required final paper layout still need review.

## Validation

Run from `ThaqwaHiveFlutter`:

```powershell
flutter analyze
flutter test
flutter build apk --release
```

Local Firestore-rule tests (no production writes):

```powershell
npm --prefix tools/firebase_tests install
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
$env:PATH="$env:JAVA_HOME\bin;$env:PATH"
node tools/firebase_tests/node_modules/firebase-tools/lib/bin/firebase.js emulators:exec --project demo-thaqwahive --only firestore "npm --prefix tools/firebase_tests test"
```

The coding environment blocked Java execution and Firebase CLI login-file access,
even after filesystem permission was granted. Emulator tests and live deployment
were therefore not completed here. Flutter tests cover workflow services and
inventory/cart layouts at 320, 390 and 600 logical pixels; these do not substitute
for server-rule tests or real account testing.

## KIV and acceptance

- Flutter run / startup issue remains on KIV at the user's request.
- Publish rules and test real SV, PM, Driver and Owner accounts.
- Check offline errors, failed saves, export/share on the phone, and release APK
  opening repeatedly without a computer attached before the business demo.
- Automated push notification code is prepared, but production delivery needs
  the Web Push public key and deployed Cloud Functions. Shift reminders,
  forecasting, automatic backups, and exact original-form printing are not
  implemented.

## Code locations

- `lib/screens/orders`: shared review, PM/Driver dashboards, purchase totals.
- `lib/screens/owner`: administration and reports.
- `lib/screens/supervisor`: ordering and daily report forms/history.
- `lib/services/workflow_service.dart`: transactions, revisions, verification,
  assignment, collection, delivery, audit events.
- `lib/services/item_service.dart`: live catalog and non-overwriting import.
- `lib/services/demo_service.dart`: labelled demo fixtures, opt-in only.
- `lib/modules/excel_export/workbook_export.dart`: XLSX generation and sharing.
- `test`: local workflow and widget regression tests.
- `tools/firebase_tests`: real Firestore emulator permission tests.
