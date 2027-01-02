import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../models/cash_models.dart';
import '../services/receipt_reminders.dart';

/// An entry's title with a small "No receipt" tag after it when the entry
/// should have a receipt photo (Settings › Receipts to keep) but has none.
class EntryTitle extends StatelessWidget {
  final String text;
  final CashEntry entry;
  const EntryTitle(this.text, this.entry, {super.key});

  @override
  Widget build(BuildContext context) {
    if (!ReceiptReminders.missing(entry)) return Text(text);
    final theme = Theme.of(context);
    final color = theme.colorScheme.tertiary;
    return Text.rich(
      TextSpan(
        text: '$text  ',
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: color),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long_outlined, size: 12, color: color),
                  const SizedBox(width: 3),
                  Text(
                    tr('No receipt', 'Tiada resit'),
                    style: theme.textTheme.labelSmall?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
