import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../models/family_tree.dart';
import '../models/records.dart';
import '../services/keluarga_store.dart';
import 'common.dart';

/// Ways to add a new person next to someone already in the tree.
enum AddAs { father, mother, spouse, child, sibling }

String addAsLabel(AddAs a) => switch (a) {
  AddAs.father => tr('Father', 'Bapa'),
  AddAs.mother => tr('Mother', 'Ibu'),
  AddAs.spouse => tr('Spouse', 'Pasangan'),
  AddAs.child => tr('Child', 'Anak'),
  AddAs.sibling => tr('Brother or sister', 'Adik-beradik'),
};

/// Add or edit one person. For a new person, [addAs] + [relative] say how
/// they are linked (e.g. "father of Ali"); [isMe] marks the first person.
class PersonEditScreen extends StatefulWidget {
  final String? personId; // null = new person
  final AddAs? addAs;
  final Person? relative;
  final bool isMe;

  const PersonEditScreen({
    super.key,
    this.personId,
    this.addAs,
    this.relative,
    this.isMe = false,
  });

  @override
  State<PersonEditScreen> createState() => _PersonEditScreenState();
}

class _PersonEditScreenState extends State<PersonEditScreen> {
  final store = KeluargaStore.instance;
  late final Map<String, dynamic> _data;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: _data['name'] as String?);
  late final _birth = TextEditingController(
    text: dateInputText(dateFromText(_data['birth'] as String?)),
  );
  late final _birthPlace = TextEditingController(
    text: _data['birthPlace'] as String?,
  );
  late final _death = TextEditingController(
    text: dateInputText(dateFromText(_data['death'] as String?)),
  );
  late final _deathPlace = TextEditingController(
    text: _data['deathPlace'] as String?,
  );
  late final _notes = TextEditingController(text: _data['notes'] as String?);

  bool get _isNew => widget.personId == null;

  @override
  void initState() {
    super.initState();
    final existing = widget.personId == null
        ? null
        : store.rec('person', widget.personId!);
    _data = existing == null
        ? {'id': newId('p')}
        : Map<String, dynamic>.of(existing.data);
    if (_isNew) {
      final r = widget.relative;
      switch (widget.addAs) {
        case AddAs.father:
          _data['sex'] = 'm';
        case AddAs.mother:
          _data['sex'] = 'f';
        case AddAs.spouse:
          if (r?.isMale == true) _data['sex'] = 'f';
          if (r?.isFemale == true) _data['sex'] = 'm';
        case AddAs.child:
          final spouses = store.tree.spousesOf(r!);
          final other = spouses.length == 1 ? spouses.first : null;
          for (final parent in [r, ?other]) {
            if (parent.isFemale) {
              _data['mother'] = parent.id;
            } else {
              _data['father'] = parent.id;
            }
          }
        case AddAs.sibling:
          final rec = store.rec('person', r!.id)!;
          _data['father'] = rec.str('father');
          _data['mother'] = rec.str('mother');
        case null:
      }
    }
  }

  /// Checks a date box; returns an error text or null.
  String? _checkDate(String? v) {
    try {
      parseDateInput(v ?? '');
      return null;
    } on FormatException {
      return tr(
        'Use day/month/year, month/year or year',
        'Guna hari/bulan/tahun, bulan/tahun atau tahun',
      );
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    _data['name'] = _name.text.trim();
    _data['birth'] = dateToText(parseDateInput(_birth.text));
    _data['birthPlace'] = _birthPlace.text.trim();
    _data['death'] = dateToText(parseDateInput(_death.text));
    _data['deathPlace'] = _deathPlace.text.trim();
    _data['notes'] = _notes.text.trim();
    if (_data['death'] != null) _data['deceased'] = true;
    final id = _data['id'] as String;
    await store.put('person', _data);

    // Link the new person to the relative they were added for.
    final r = widget.relative;
    if (_isNew && r != null) {
      switch (widget.addAs) {
        case AddAs.father || AddAs.mother:
          final child = Map<String, dynamic>.of(
            store.rec('person', r.id)!.data,
          );
          final key = widget.addAs == AddAs.father ? 'father' : 'mother';
          final otherKey = key == 'father' ? 'mother' : 'father';
          child[key] = id;
          await store.put('person', child);
          final other = child[otherKey] as String?;
          if (other != null) await store.ensureCouple(id, other);
        case AddAs.spouse:
          await store.ensureCouple(r.id, id);
        default:
      }
    }
    if (widget.isMe) await store.setMe(id);
    if (mounted) Navigator.pop(context, id);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Remove ${_name.text}?', 'Buang ${_name.text}?')),
        content: Text(
          tr(
            'Removes this person and their links from the tree, for everyone in the family.',
            'Buang orang ini dan kaitannya dari salasilah, untuk semua ahli keluarga.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Remove', 'Buang')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.removePerson(_data['id'] as String);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.relative;
    final title = _isNew
        ? (widget.addAs != null && r != null
              ? tr(
                  'Add ${addAsLabel(widget.addAs!).toLowerCase()} of ${r.name}',
                  'Tambah ${addAsLabel(widget.addAs!).toLowerCase()} ${r.name}',
                )
              : widget.isMe
              ? tr('Add yourself', 'Tambah diri anda')
              : tr('Add person', 'Tambah orang'))
        : tr('Edit', 'Ubah');
    final deceased = _data['deceased'] == true;
    final id = _data['id'] as String;
    final others = store.tree.people.values.where((p) => p.id != id).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    Widget parentPicker(String key, String label, Sex sex) {
      final options = others.where((p) => p.sex != _opposite(sex)).toList();
      final value = options.any((p) => p.id == _data[key])
          ? _data[key] as String
          : null;
      return DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem(value: null, child: Text(tr('Not set', 'Tiada'))),
          for (final p in options)
            DropdownMenuItem(value: p.id, child: Text(p.name)),
        ],
        onChanged: (v) => setState(() => _data[key] = v),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: tr('Remove', 'Buang'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: tr('Full name', 'Nama penuh'),
              ),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? tr('Name needed', 'Nama diperlukan')
                  : null,
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'm', label: Text(tr('Male', 'Lelaki'))),
                ButtonSegment(
                  value: 'f',
                  label: Text(tr('Female', 'Perempuan')),
                ),
              ],
              emptySelectionAllowed: true,
              selected: {?_data['sex'] as String?},
              onSelectionChanged: (s) =>
                  setState(() => _data['sex'] = s.firstOrNull),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _birth,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: tr('Date of birth', 'Tarikh lahir'),
                hintText: tr(
                  'e.g. 23/10/1982 or 1950 or ~1850',
                  'cth. 23/10/1982 atau 1950 atau ~1850',
                ),
              ),
              validator: _checkDate,
            ),
            TextFormField(
              controller: _birthPlace,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: tr('Place of birth', 'Tempat lahir'),
                hintText: tr('e.g. Gombak, Selangor', 'cth. Gombak, Selangor'),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Passed away', 'Telah meninggal dunia')),
              value: deceased,
              onChanged: (v) => setState(() => _data['deceased'] = v),
            ),
            if (deceased) ...[
              TextFormField(
                controller: _death,
                keyboardType: TextInputType.datetime,
                decoration: InputDecoration(
                  labelText: tr('Date of death', 'Tarikh meninggal'),
                ),
                validator: _checkDate,
              ),
              TextFormField(
                controller: _deathPlace,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: tr('Place of death', 'Tempat meninggal'),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (widget.addAs != AddAs.father &&
                widget.addAs != AddAs.mother) ...[
              parentPicker('father', tr('Father', 'Bapa'), Sex.male),
              parentPicker('mother', tr('Mother', 'Ibu'), Sex.female),
            ],
            const SizedBox(height: 8),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: tr('Notes', 'Catatan'),
                hintText: tr(
                  'Stories, work, where they lived...',
                  'Kisah, pekerjaan, tempat tinggal...',
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: Text(tr('Save', 'Simpan'))),
          ],
        ),
      ),
    );
  }
}

Sex _opposite(Sex s) => switch (s) {
  Sex.male => Sex.female,
  Sex.female => Sex.male,
  Sex.unknown => Sex.unknown,
};

/// Edit the marriage date / divorce of [a] and [b].
Future<void> editCouple(BuildContext context, Person a, Person b) async {
  final store = KeluargaStore.instance;
  final rec = store.coupleOf(a.id, b.id);
  final data = rec == null
      ? <String, dynamic>{'id': newId('c'), 'a': a.id, 'b': b.id}
      : Map<String, dynamic>.of(rec.data);
  final date = TextEditingController(
    text: dateInputText(dateFromText(data['married'] as String?)),
  );
  var divorced = data['divorced'] == true;
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text('${a.name} & ${b.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: date,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: tr('Date of marriage', 'Tarikh berkahwin'),
                hintText: tr(
                  'e.g. 5/5/1980 or 1949',
                  'cth. 5/5/1980 atau 1949',
                ),
                errorText: error,
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Divorced', 'Bercerai')),
              value: divorced,
              onChanged: (v) => setState(() => divorced = v!),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'unlink'),
            child: Text(tr('Not a couple', 'Bukan pasangan')),
          ),
          FilledButton(
            onPressed: () {
              try {
                parseDateInput(date.text);
                Navigator.pop(c, 'save');
              } on FormatException {
                setState(() => error = tr('Not a date', 'Bukan tarikh'));
              }
            },
            child: Text(tr('Save', 'Simpan')),
          ),
        ],
      ),
    ),
  );
  if (result == 'save') {
    data['married'] = dateToText(parseDateInput(date.text));
    data['divorced'] = divorced;
    await store.put('couple', data);
  } else if (result == 'unlink' && rec != null) {
    await store.remove('couple', rec.id);
  }
}

/// Small helper for screens: the colour dot + name of a person.
Widget personLabel(Person p) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    PersonAvatar(p, radius: 10),
    const SizedBox(width: 6),
    Text(p.name),
  ],
);
