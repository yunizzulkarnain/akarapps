import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:akarapps/features/cash/cloud/cash_sync.dart';
import 'package:akarapps/features/cash/cloud/cloud_api.dart';
import 'package:akarapps/features/cash/cloud/note_cipher.dart';
import 'package:akarapps/features/cash/models/cash_models.dart';
import 'package:akarapps/features/cash/services/cash_book.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory copy of the Worker's rules (newest "updated" wins, seq numbers,
/// paged pull) so sync can be tested without a network.
class FakeCloud extends CloudApi {
  FakeCloud() : super('http://fake');
  final rows = <String, Map<String, dynamic>>{}; // "kind:id" -> row
  int seq = 0;
  int pageSize = 3; // small, to test paging
  final files = <String, List<int>>{};

  @override
  Future<void> putFile(String name, List<int> bytes) async =>
      files[name] = bytes;

  @override
  Future<Uint8List> getFile(String name) async =>
      Uint8List.fromList(files[name]!);

  @override
  Future<void> deleteFile(String name) async => files.remove(name);

  @override
  Future<void> push(List<Map<String, dynamic>> items) async {
    for (final it in items) {
      final key = '${it['kind']}:${it['id']}';
      final old = rows[key];
      if (old == null || (it['updated'] as int) >= (old['updated'] as int)) {
        rows[key] = {...it, 'seq': ++seq};
      }
    }
  }

  @override
  Future<(List<Map<String, dynamic>>, int, bool)> pull(int since) async {
    final list = rows.values.where((r) => (r['seq'] as int) > since).toList()
      ..sort((a, b) => (a['seq'] as int).compareTo(b['seq'] as int));
    final page = list.take(pageSize).toList();
    return (
      page,
      page.isEmpty ? since : page.last['seq'] as int,
      list.length > pageSize,
    );
  }
}

void main() {
  late NoteCipher cipher;
  setUpAll(() async {
    // Few rounds: fast test. The app uses 100,000.
    cipher = await NoteCipher.fromPassword(
      'rahsia123',
      List.filled(16, 1),
      rounds: 1000,
    );
  });

  test('notes: encrypt/decrypt, wrong password fails the check', () async {
    final enc = await cipher.encrypt('aircond compressor');
    expect(enc, startsWith('enc1:'));
    expect(enc, isNot(contains('aircond')));
    expect(await cipher.decrypt(enc), 'aircond compressor');
    expect(await cipher.encrypt(''), '');
    expect(await cipher.decrypt('plain old note'), 'plain old note');

    final check = await cipher.makeCheck();
    expect(await cipher.passesCheck(check), isTrue);
    final wrong = await NoteCipher.fromPassword(
      'salah',
      List.filled(16, 1),
      rounds: 1000,
    );
    expect(await wrong.passesCheck(check), isFalse);
  });

  test(
    'two phones sync through the cloud; notes never sent in clear',
    () async {
      final cloud = FakeCloud();
      final phoneA = CashBook.fresh();
      final acc = phoneA.accounts.first;
      final cat = phoneA.categories(income: false).first;
      final e = CashEntry(
        type: EntryType.expense,
        amountSen: 3050,
        accountId: acc.id,
        categoryId: cat.id,
        note: 'nasi lemak',
        time: DateTime(2026, 11, 29),
      );
      await phoneA.putEntry(e);
      final (_, sent) = await CashSync(phoneA, cloud, cipher).run();
      expect(sent, greaterThan(10)); // defaults + entry
      expect(phoneA.pending, isEmpty);
      expect(jsonEncode(cloud.rows), isNot(contains('nasi lemak')));

      // A brand-new phone gets everything (over several pages).
      final phoneB = CashBook.fresh()..pending.clear();
      final (got, _) = await CashSync(phoneB, cloud, cipher).run();
      expect(got, cloud.rows.length);
      expect(phoneB.entries.single.note, 'nasi lemak');
      expect(phoneB.categoryById(cat.id)?.name, cat.name);

      // Phone B deletes it; phone A learns about the delete.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await phoneB.deleteEntry(phoneB.entries.single);
      await CashSync(phoneB, cloud, cipher).run();
      await CashSync(phoneA, cloud, cipher).run();
      expect(phoneA.entries, isEmpty);
    },
  );

  test('the newer edit wins over an older one', () async {
    final cloud = FakeCloud();
    final a = CashBook.fresh();
    final acc = a.accounts.first.id;
    final e = CashEntry(
      type: EntryType.expense,
      amountSen: 100,
      accountId: acc,
      time: DateTime(2026, 11, 29),
      updatedAt: 1000,
    );
    await a.putEntry(e);
    await CashSync(a, cloud, cipher).run();

    // Old copy (updated 500) arriving later must not overwrite.
    await cloud.push([
      {
        'kind': 'entry',
        'id': e.id,
        'updated': 500,
        'deleted': false,
        'data': jsonEncode({...e.toJson(), 'sen': 999, 'updated': 500}),
      },
    ]);
    await CashSync(a, cloud, cipher).run();
    expect(a.entries.single.amountSen, 100);
  });

  test('new notes password: notes are re-sent with the new key', () async {
    final cloud = FakeCloud();
    final phone = CashBook.fresh();
    await phone.putEntry(
      CashEntry(
        type: EntryType.expense,
        amountSen: 500,
        accountId: phone.accounts.first.id,
        categoryId: phone.categories(income: false).first.id,
        note: 'kopi',
        time: DateTime(2026, 11, 29),
      ),
    );
    await CashSync(phone, cloud, cipher).run();

    final newCipher = await NoteCipher.fromPassword(
      'baru12345',
      List.filled(16, 2),
      rounds: 1000,
    );
    phone.markTextForResend();
    await CashSync(phone, cloud, newCipher).run();

    final row = cloud.rows.values.firstWhere((r) => r['kind'] == 'entry');
    final note = jsonDecode(row['data'] as String)['note'] as String;
    expect(await newCipher.decrypt(note), 'kopi');
    expect(() => cipher.decrypt(note), throwsA(anything));
  });

  test('receipts: uploaded encrypted, deletes reach the cloud', () async {
    final cloud = FakeCloud();
    final phone = CashBook.fresh();
    final photo = Uint8List.fromList(List.generate(500, (i) => i % 251));
    final onPhone = {'r1.jpg': photo};
    phone.markFileUpload('r1.jpg');
    phone.markFileUpload('gone.jpg'); // not on this phone: skipped
    await CashSync(
      phone,
      cloud,
      cipher,
      readFile: (n) async => onPhone[n],
    ).run();
    expect(phone.pendingUploads, isEmpty);
    expect(cloud.files.keys, ['r1.jpg']);
    expect(cloud.files['r1.jpg'], isNot(photo)); // encrypted
    expect(await cipher.decryptBytes(cloud.files['r1.jpg']!), photo);

    phone.markFileDelete('r1.jpg');
    await CashSync(phone, cloud, cipher, readFile: (n) async => null).run();
    expect(cloud.files, isEmpty);
    expect(phone.pendingDeletes, isEmpty);
  });

  test('old saves upload every existing receipt once', () async {
    final dir = await Directory.systemTemp.createTemp('akarcash');
    final f = File('${dir.path}/akarcash.json');
    await f.writeAsString(
      jsonEncode({
        'entries': [
          CashEntry(
            type: EntryType.expense,
            amountSen: 1,
            accountId: 'a',
            files: ['x.jpg'],
            time: DateTime(2026),
          ).toJson(),
        ],
      }),
    );
    final book = await CashBook.loadFrom(f);
    expect(book.pendingUploads, {'x.jpg'});
    await dir.delete(recursive: true);
  });
}
