# Excel / Export Module

Put Excel, CSV, and report export code in this folder.

Current approach:

- Firestore stores the app data.
- Export code converts Firestore/order data into CSV text that Excel can open.
- Later, this module can be upgraded to generate real `.xlsx` files.

Keep export logic out of screen files so owner/report screens stay easy to read.
