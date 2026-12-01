# Document Exports

`workbook_export.dart` creates Excel workbooks for orders, daily transactions,
purchase totals, and order history reports. Item import templates are created
in `../item_import/item_import_spreadsheet.dart`.

`../pdf_export/pdf_export_service.dart` builds printable PDFs from those same
workbooks, so both formats use the same data. Import-template PDFs are for
reference only; use the Excel template when uploading items.
