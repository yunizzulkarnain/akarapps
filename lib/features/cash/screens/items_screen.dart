import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../logic/amount_mask.dart';
import '../logic/money.dart';
import '../logic/shop_items.dart';
import '../models/cash_models.dart';
import '../services/cash_book.dart';
import 'scanner_screen.dart';

/// The products of one entry (e.g. a Lotus shop): scan each barcode or type
/// an item in. A barcode seen before fills in its name and last price.
/// Going back returns the list to the entry screen (saved with the entry).
class ItemsScreen extends StatefulWidget {
  final List<ShopItem> items;
  final CashBook book;
  final int? entrySen; // the entry's amount, to compare with
  const ItemsScreen({
    super.key,
    required this.items,
    required this.book,
    this.entrySen,
  });

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  late final List<ShopItem> _items = [...widget.items];

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (code == null || !mounted) return;
    // Same barcode already in this list: one more of it.
    final here = _items.indexWhere((i) => i.code == code);
    if (here >= 0) {
      final i = _items[here];
      setState(
        () => _items[here] = ShopItem(
          code: i.code,
          name: i.name,
          qty: i.qty + 1,
          priceSen: i.unitSen * (i.qty + 1).round(),
        ),
      );
      _snack(tr('${i.name}: one more', '${i.name}: tambah satu'));
      return;
    }
    final seen = lastItemFor(code, widget.book.entries);
    await _edit(
      null,
      ShopItem(
        code: code,
        name: seen?.name ?? '',
        priceSen: seen?.unitSen ?? 0,
      ),
    );
  }

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  /// Add ([index] null) or change one item.
  Future<void> _edit(int? index, ShopItem start) async {
    final name = TextEditingController(text: start.name);
    final qty = TextEditingController(
      text: start.qty == start.qty.roundToDouble()
          ? start.qty.toInt().toString()
          : start.qty.toString(),
    );
    final price = TextEditingController(
      text: start.priceSen > 0
          ? formatRm(start.priceSen, withSymbol: false)
          : '',
    );
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          index == null
              ? tr('Add item', 'Tambah barang')
              : tr('Item', 'Barang'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (start.code.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${tr('Barcode', 'Kod bar')} ${start.code}',
                  style: Theme.of(c).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: name,
              autofocus: start.name.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tr('Name, e.g. Milo 1kg', 'Nama, cth. Milo 1kg'),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: qty,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: tr('How many', 'Bil.'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: price,
                    autofocus: start.name.isNotEmpty,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: tr('Price each', 'Harga seunit'),
                      prefixText: 'RM ',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (index != null)
            TextButton(
              onPressed: () => Navigator.pop(c, 'delete'),
              child: Text(tr('Delete', 'Padam')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'save'),
            child: Text(tr('Save', 'Simpan')),
          ),
        ],
      ),
    );
    if (r == 'delete' && index != null) {
      setState(() => _items.removeAt(index));
      return;
    }
    if (r != 'save' || name.text.trim().isEmpty) return;
    final q = double.tryParse(qty.text.trim()) ?? 1;
    final unit = parseRm(price.text) ?? 0;
    final item = ShopItem(
      code: start.code,
      name: name.text.trim(),
      qty: q <= 0 ? 1 : q,
      priceSen: (unit * (q <= 0 ? 1 : q)).round(),
    );
    setState(() => index == null ? _items.add(item) : _items[index] = item);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = itemsTotal(_items);
    final entrySen = widget.entrySen;
    final sunk = AppLook.of(context).sunken;
    String qtyText(double q) =>
        q == q.roundToDouble() ? q.toInt().toString() : q.toString();
    final rows = [
      for (var i = 0; i < _items.length; i++)
        ListTile(
          title: Text(_items[i].name),
          subtitle: Text(
            [
              '${qtyText(_items[i].qty)} × ${showRm(_items[i].unitSen)}',
              if (_items[i].code.isNotEmpty) _items[i].code,
            ].join(' · '),
          ),
          trailing: Text(showRm(_items[i].priceSen)),
          onTap: () => _edit(i, _items[i]),
        ),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _items);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr('Items', 'Barang'))),
        floatingActionButton: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton.small(
              heroTag: 'type',
              tooltip: tr('Type an item', 'Taip barang'),
              onPressed: () =>
                  _edit(null, const ShopItem(name: '', priceSen: 0)),
              child: const Icon(Icons.edit_outlined),
            ),
            if (!kIsWeb) ...[
              const SizedBox(width: 12),
              FloatingActionButton.extended(
                heroTag: 'scan',
                icon: const Icon(Icons.qr_code_scanner),
                label: Text(tr('Scan', 'Imbas')),
                onPressed: _scan,
              ),
            ],
          ],
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(sunk ? 12 : 0, 8, sunk ? 12 : 0, 96),
          children: [
            ListTile(
              title: Text(
                tr('${_items.length} items', '${_items.length} barang'),
                style: theme.textTheme.titleMedium,
              ),
              subtitle: entrySen == null
                  ? null
                  : Text(
                      total == entrySen
                          ? tr('Matches the entry', 'Sama dengan rekod')
                          : tr(
                              '${showRm((entrySen - total).abs())} ${entrySen > total ? 'not listed yet' : 'more than the entry'}',
                              '${showRm((entrySen - total).abs())} ${entrySen > total ? 'belum disenarai' : 'lebih dari rekod'}',
                            ),
                    ),
              trailing: Text(showRm(total), style: theme.textTheme.titleMedium),
            ),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  tr(
                    'Scan each product\'s barcode, or type an item in. A barcode you scanned before fills in its name and price.',
                    'Imbas kod bar setiap produk, atau taip barang. Kod bar yang pernah diimbas akan isi nama dan harga.',
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else if (sunk)
              SunkCard(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      rows[i],
                    ],
                  ],
                ),
              )
            else
              ...rows,
          ],
        ),
      ),
    );
  }
}
