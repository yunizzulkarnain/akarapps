import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
import '../cloud/keluarga_cloud.dart';
import '../models/family_tree.dart';
import '../models/records.dart';
import '../services/keluarga_store.dart';

/// Ways to add a new person next to someone already in the tree.
enum AddAs { father, mother, spouse, child, sibling }

String addAsLabel(AddAs a) => switch (a) {
  AddAs.father => tr('Father', 'Bapa'),
  AddAs.mother => tr('Mother', 'Ibu'),
  AddAs.spouse => tr('Spouse', 'Pasangan'),
  AddAs.child => tr('Child', 'Anak'),
  AddAs.sibling => tr('Brother or sister', 'Adik-beradik'),
};

/// Opens the add/edit form as a pop-up sheet. For a new person, [addAs] +
/// [relative] say how they are linked ("father of Ali"); [isMe] marks the
/// first person as "me". Only the name is required.
Future<void> showPersonForm(
  BuildContext context, {
  String? personId,
  AddAs? addAs,
  Person? relative,
  bool isMe = false,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => Padding(
      // Lift the form above the keyboard.
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: _PersonForm(
        personId: personId,
        addAs: addAs,
        relative: relative,
        isMe: isMe,
      ),
    ),
  );
}

class _PersonForm extends StatefulWidget {
  final String? personId;
  final AddAs? addAs;
  final Person? relative;
  final bool isMe;

  const _PersonForm({
    this.personId,
    this.addAs,
    this.relative,
    this.isMe = false,
  });

  @override
  State<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<_PersonForm> {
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
  late final _race = TextEditingController(text: _data['race'] as String?);
  late final _ethnic = TextEditingController(text: _data['ethnic'] as String?);
  late final _edu = TextEditingController(text: _data['education'] as String?);
  late final _job = TextEditingController(text: _data['occupation'] as String?);
  late final _religion = TextEditingController(
    text: _data['religion'] as String?,
  );
  bool _more = false; // show the optional fields

  /// Gender is fixed when adding a father, mother, or the spouse of
  /// someone whose gender is known (a spouse is always the other gender).
  bool get _sexLocked =>
      _isNew &&
      (widget.addAs == AddAs.father ||
          widget.addAs == AddAs.mother ||
          (widget.addAs == AddAs.spouse &&
              widget.relative?.sex != Sex.unknown));
  bool _uploading = false;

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
    // Editing someone with details filled in: show all fields.
    _more = existing != null && _data.keys.length > 5;
    if (!_isNew) return;
    final r = widget.relative;
    // Race and ethnic group usually follow the father's side: start with
    // the relative's for a father, child or sibling (can be changed).
    if (r != null &&
        {AddAs.father, AddAs.child, AddAs.sibling}.contains(widget.addAs)) {
      final from = store.rec('person', r.id);
      _data['race'] = from?.str('race');
      _data['ethnic'] = from?.str('ethnic');
      _data['religion'] = from?.str('religion');
    }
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
          _data[parent.isFemale ? 'mother' : 'father'] = parent.id;
        }
      case AddAs.sibling:
        final rec = store.rec('person', r!.id)!;
        _data['father'] = rec.str('father');
        _data['mother'] = rec.str('mother');
      case null:
    }
  }

  String? _checkDate(String? v) {
    try {
      parseDateInput(v ?? '');
      return null;
    } on FormatException {
      return tr(
        'Use the calendar, or type 23/10/1982, 10/1982 or 1982',
        'Guna kalendar, atau taip 23/10/1982, 10/1982 atau 1982',
      );
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 800, // small enough to load fast, sharp enough for a face
      maxHeight: 800,
      imageQuality: 85,
    );
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      final type =
          (file.mimeType ?? '').contains('png') || name.endsWith('.png')
          ? 'image/png'
          : (file.mimeType ?? '').contains('webp') || name.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      final url = await KeluargaCloud.instance.api.uploadPhoto(
        store.treeId!,
        bytes,
        type,
      );
      setState(() => _data['photo'] = url);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Photo upload failed: $e', 'Gagal muat naik: $e')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// A spouse is always the other gender, and a father is a man and a
  /// mother a woman. Returns an error text, or null when the chosen gender
  /// fits every link this person has.
  String? _genderProblem() {
    final sex = switch (_data['sex']) {
      'm' => Sex.male,
      'f' => Sex.female,
      _ => Sex.unknown,
    };
    if (sex == Sex.unknown) return null;
    final id = _data['id'] as String;
    final me = store.tree.person(id);
    final spouses = [
      if (me != null) ...store.tree.spousesOf(me),
      if (_isNew && widget.addAs == AddAs.spouse) ?widget.relative,
    ];
    for (final s in spouses) {
      if (s.sex == sex) {
        return tr(
          '${s.name} is their spouse, so they must be the other gender.',
          '${s.name} ialah pasangannya, jadi jantina mesti berlainan.',
        );
      }
    }
    for (final r in store.records.values) {
      if (r.kind != 'person' || r.deleted) continue;
      if (sex == Sex.female && r.str('father') == id) {
        return tr(
          'Set as the father of ${r.str('name')}, so must be male.',
          'Ditetapkan sebagai bapa ${r.str('name')}, jadi mesti lelaki.',
        );
      }
      if (sex == Sex.male && r.str('mother') == id) {
        return tr(
          'Set as the mother of ${r.str('name')}, so must be female.',
          'Ditetapkan sebagai ibu ${r.str('name')}, jadi mesti perempuan.',
        );
      }
    }
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final problem = _genderProblem();
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    _data['name'] = _name.text.trim();
    _data['birth'] = dateToText(parseDateInput(_birth.text));
    _data['birthPlace'] = _birthPlace.text.trim();
    _data['death'] = dateToText(parseDateInput(_death.text));
    _data['deathPlace'] = _deathPlace.text.trim();
    _data['notes'] = _notes.text.trim();
    _data['race'] = _race.text.trim();
    _data['ethnic'] = _ethnic.text.trim();
    _data['religion'] = _religion.text.trim();
    _data['occupation'] = _job.text.trim();
    _data['education'] = _edu.text.trim();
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
          child[key] = id;
          await store.put('person', child);
          final other = child[key == 'father' ? 'mother' : 'father'];
          if (other is String) await store.ensureCouple(id, other);
        case AddAs.spouse:
          // Relative's gender not set yet: it is the other one.
          final sex = _data['sex'];
          if (r.sex == Sex.unknown && sex != null) {
            final rel = Map<String, dynamic>.of(
              store.rec('person', r.id)!.data,
            );
            rel['sex'] = sex == 'm' ? 'f' : 'm';
            await store.put('person', rel);
          }
          await store.ensureCouple(r.id, id);
        default:
      }
    }
    if (widget.isMe) await store.setMe(id);
    if (mounted) Navigator.pop(context);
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
    final theme = Theme.of(context);
    final title = !_isNew
        ? tr('Edit', 'Ubah')
        : widget.addAs != null && r != null
        ? tr(
            'Add ${addAsLabel(widget.addAs!).toLowerCase()} of ${r.name}',
            'Tambah ${addAsLabel(widget.addAs!).toLowerCase()} ${r.name}',
          )
        : widget.isMe
        ? tr('Add yourself', 'Tambah diri anda')
        : tr('Add person', 'Tambah orang');
    final deceased = _data['deceased'] == true;
    final id = _data['id'] as String;
    final others = store.tree.people.values.where((p) => p.id != id).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final photo = _data['photo'] as String?;

    Widget parentPicker(String key, Sex notSex) {
      final options = others.where((p) => p.sex != notSex).toList();
      final value = options.any((p) => p.id == _data[key])
          ? _data[key] as String
          : null;
      return DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        items: [
          DropdownMenuItem(value: null, child: Text(tr('Not set', 'Tiada'))),
          for (final p in options)
            DropdownMenuItem(value: p.id, child: Text(p.name)),
        ],
        onChanged: (v) => setState(() => _data[key] = v),
      );
    }

    Widget text(TextEditingController c, {String? hint, int maxLines = 1}) =>
        TextFormField(
          controller: c,
          maxLines: maxLines,
          minLines: 1,
          textCapitalization: maxLines > 1
              ? TextCapitalization.sentences
              : TextCapitalization.words,
          decoration: InputDecoration(hintText: hint),
        );

    // Laid out like AkarCash's entry form: a label on the left, the field
    // on the right, a thin line between rows.
    return Form(
      key: _form,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                if (!_isNew)
                  IconButton(
                    tooltip: tr('Remove', 'Buang'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _delete,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Center(child: _photoButton(photo)),
          ),
          FormRow(
            label: tr('Name *', 'Nama *'),
            child: TextFormField(
              controller: _name,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: tr('Full name', 'Nama penuh'),
              ),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? tr('Name needed', 'Nama diperlukan')
                  : null,
              onFieldSubmitted: (_) => _save(),
            ),
          ),
          FormRow(
            label: tr('Gender', 'Jantina'),
            child: PillTabs<String>(
              segments: [
                ButtonSegment(value: 'm', label: Text(tr('Male', 'Lelaki'))),
                ButtonSegment(
                  value: 'f',
                  label: Text(tr('Female', 'Perempuan')),
                ),
              ],
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              selected: {?_data['sex'] as String?},
              onSelectionChanged: _sexLocked
                  ? null
                  : (s) => setState(() => _data['sex'] = s.firstOrNull),
            ),
          ),
          FormRow(
            label: tr('Born', 'Lahir'),
            child: DateField(controller: _birth, validator: _checkDate),
          ),
          if (!_more)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.expand_more),
                  label: Text(
                    tr(
                      'More: place, race, religion, education, job, parents, notes',
                      'Lagi: tempat, bangsa, agama, pendidikan, kerja, ibu bapa, catatan',
                    ),
                  ),
                  onPressed: () => setState(() => _more = true),
                ),
              ),
            ),
          if (_more) ...[
            FormRow(
              label: tr('Birthplace', 'Tempat lahir'),
              child: text(
                _birthPlace,
                hint: tr('e.g. Gombak, Selangor', 'cth. Gombak, Selangor'),
              ),
            ),
            FormRow(
              label: tr('Race', 'Bangsa'),
              child: SuggestField(
                controller: _race,
                options: raceOptions(store.tree),
              ),
            ),
            FormRow(
              label: tr('Ethnic', 'Suku'),
              child: SuggestField(
                controller: _ethnic,
                hint: tr('e.g. Minangkabau, Jawa', 'cth. Minangkabau, Jawa'),
                options: ethnicOptions(store.tree),
              ),
            ),
            FormRow(
              label: tr('Religion', 'Agama'),
              child: SuggestField(
                controller: _religion,
                options: religionOptions(store.tree),
              ),
            ),
            FormRow(
              label: tr('Education', 'Pendidikan'),
              child: SuggestField(
                controller: _edu,
                hint: tr('Highest, e.g. SPM', 'Tertinggi, cth. SPM'),
                options: educationOptions(store.tree),
              ),
            ),
            FormRow(
              label: tr('Occupation', 'Pekerjaan'),
              child: SuggestField(
                controller: _job,
                hint: tr('e.g. Teacher, Retired', 'cth. Guru, Pesara'),
                options: occupationOptions(store.tree),
              ),
            ),
            if (widget.addAs != AddAs.father &&
                widget.addAs != AddAs.mother) ...[
              FormRow(
                label: tr('Father', 'Bapa'),
                child: parentPicker('father', Sex.female),
              ),
              FormRow(
                label: tr('Mother', 'Ibu'),
                child: parentPicker('mother', Sex.male),
              ),
            ],
            FormRow(
              label: tr('Passed away', 'Meninggal'),
              child: Align(
                alignment: Alignment.centerRight,
                child: Switch(
                  value: deceased,
                  onChanged: (v) => setState(() => _data['deceased'] = v),
                ),
              ),
            ),
            if (deceased) ...[
              FormRow(
                label: tr('Died', 'Tarikh'),
                child: DateField(controller: _death, validator: _checkDate),
              ),
              FormRow(
                label: tr('Place', 'Tempat'),
                child: text(
                  _deathPlace,
                  hint: tr('Place of death', 'Tempat meninggal'),
                ),
              ),
            ],
            FormRow(
              label: tr('Notes', 'Catatan'),
              child: text(
                _notes,
                maxLines: 4,
                hint: tr(
                  'Stories, where they lived...',
                  'Kisah, tempat tinggal...',
                ),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: FilledButton.icon(
              icon: const Icon(Icons.check),
              onPressed: _uploading ? null : _save,
              label: Text(tr('Save', 'Simpan')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoButton(String? photo) {
    final theme = Theme.of(context);
    return MenuAnchor(
      builder: (context, menu, _) => InkWell(
        customBorder: const CircleBorder(),
        onTap: _uploading
            ? null
            : () => menu.isOpen ? menu.close() : menu.open(),
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              foregroundImage: photo == null ? null : NetworkImage(photo),
              child: const Icon(Icons.add_a_photo_outlined),
            ),
            if (_uploading) const CircularProgressIndicator(),
          ],
        ),
      ),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.photo_library_outlined),
          onPressed: () => _pickPhoto(ImageSource.gallery),
          child: Text(tr('Choose photo', 'Pilih gambar')),
        ),
        if (!kIsWeb)
          MenuItemButton(
            leadingIcon: const Icon(Icons.photo_camera_outlined),
            onPressed: () => _pickPhoto(ImageSource.camera),
            child: Text(tr('Take photo', 'Ambil gambar')),
          ),
        if (photo != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.hide_image_outlined),
            onPressed: () => setState(() => _data.remove('photo')),
            child: Text(tr('Remove photo', 'Buang gambar')),
          ),
      ],
    );
  }
}

/// Race choices: common Malaysian ones plus any already used in the tree.
List<String> raceOptions(FamilyTree tree) => _merge(
  Lang.isMalay
      ? [
          'Melayu',
          'Cina',
          'India',
          'Bumiputera Sabah',
          'Bumiputera Sarawak',
          'Orang Asli',
          'Siam',
          'Serani',
          'Arab',
          'Lain-lain',
        ]
      : [
          'Malay',
          'Chinese',
          'Indian',
          'Sabah Bumiputera',
          'Sarawak Bumiputera',
          'Orang Asli',
          'Siamese',
          'Eurasian',
          'Arab',
          'Other',
        ],
  tree.people.values.map((p) => p.race),
);

/// One row of the form: label on the left, the field on the right, a thin
/// line below (the same layout as AkarCash's entry form).
class FormRow extends StatelessWidget {
  final String label;
  final Widget child;
  const FormRow({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: TextStyle(color: theme.hintColor)),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Highest education choices (Malaysian levels), plus any already used.
List<String> educationOptions(FamilyTree tree) => _merge(
  Lang.isMalay
      ? [
          'Tiada sekolah formal',
          'Sekolah rendah',
          'SRP / PMR / PT3',
          'SPM',
          'STPM / A-Level',
          'Sekolah agama / pondok',
          'Sijil',
          'Diploma',
          'Ijazah Sarjana Muda',
          'Sarjana',
          'PhD',
        ]
      : [
          'No formal schooling',
          'Primary school',
          'SRP / PMR / PT3',
          'SPM',
          'STPM / A-Level',
          'Religious school / pondok',
          'Certificate',
          'Diploma',
          "Bachelor's degree",
          "Master's degree",
          'PhD',
        ],
  tree.people.values.map((p) => p.education),
);

/// Occupation choices: common ones plus any already used in the tree.
List<String> occupationOptions(FamilyTree tree) => _merge(
  Lang.isMalay
      ? [
          'Guru',
          'Pensyarah',
          'Doktor',
          'Jururawat',
          'Jurutera',
          'Akauntan',
          'Peguam',
          'Kakitangan kerajaan',
          'Askar',
          'Polis',
          'Peniaga',
          'Usahawan',
          'Petani',
          'Nelayan',
          'Penoreh getah',
          'Pemandu',
          'Kerani',
          'Imam',
          'Suri rumah',
          'Pesara',
          'Pelajar',
        ]
      : [
          'Teacher',
          'Lecturer',
          'Doctor',
          'Nurse',
          'Engineer',
          'Accountant',
          'Lawyer',
          'Civil servant',
          'Soldier',
          'Police officer',
          'Trader',
          'Business owner',
          'Farmer',
          'Fisherman',
          'Rubber tapper',
          'Driver',
          'Clerk',
          'Imam',
          'Homemaker',
          'Retired',
          'Student',
        ],
  tree.people.values.map((p) => p.occupation),
);

/// Religion choices, plus any already used in the tree.
List<String> religionOptions(FamilyTree tree) => _merge(
  Lang.isMalay
      ? [
          'Islam',
          'Buddha',
          'Kristian',
          'Hindu',
          'Sikh',
          'Tao',
          'Konfusianisme',
          'Lain-lain',
        ]
      : [
          'Islam',
          'Buddhism',
          'Christianity',
          'Hinduism',
          'Sikhism',
          'Taoism',
          'Confucianism',
          'Other',
        ],
  tree.people.values.map((p) => p.religion),
);

/// Ethnic group (suku / keturunan) choices, plus any used in the tree.
List<String> ethnicOptions(FamilyTree tree) => _merge(const [
  'Minangkabau',
  'Jawa',
  'Bugis',
  'Banjar',
  'Mandailing',
  'Rawa',
  'Kerinci',
  'Acheh',
  'Boyan',
  'Melayu Anak Jati',
  'Arab',
  'Siam',
  'Hokkien',
  'Kantonis',
  'Hakka',
  'Teochew',
  'Hainan',
  'Foochow',
  'Tamil',
  'Malayali',
  'Telugu',
  'Punjabi',
  'Kadazandusun',
  'Bajau',
  'Murut',
  'Iban',
  'Bidayuh',
  'Melanau',
  'Orang Ulu',
], tree.people.values.map((p) => p.ethnic));

List<String> _merge(List<String> base, Iterable<String?> used) {
  final out = [...base];
  for (final u in used) {
    if (u != null && u.isNotEmpty && !out.contains(u)) out.add(u);
  }
  return out;
}

/// A text box that suggests choices while typing, but accepts any text.
class SuggestField extends StatefulWidget {
  final TextEditingController controller;
  final String? label; // null when a FormRow shows the label
  final String? hint;
  final List<String> options;

  const SuggestField({
    super.key,
    required this.controller,
    this.label,
    required this.options,
    this.hint,
  });

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        return widget.options.where(
          (o) => q.isEmpty || o.toLowerCase().contains(q),
        );
      },
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextFormField(
        controller: controller,
        focusNode: focus,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    dense: true,
                    title: Text(o),
                    onTap: () => onSelected(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A date box: pick from the calendar, or type a partial date for old
/// records ("1907", "10/1951", "~1850").
class DateField extends StatelessWidget {
  final TextEditingController controller;
  final String? label; // null when a FormRow shows the label
  final FormFieldValidator<String>? validator;

  const DateField({
    super.key,
    required this.controller,
    this.label,
    this.validator,
  });

  Future<void> _pick(BuildContext context) async {
    GDate? current;
    try {
      current = parseDateInput(controller.text);
    } on FormatException {
      current = null;
    }
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null
          ? DateTime(now.year - 30)
          : current.asDateTime,
      firstDate: DateTime(1700),
      lastDate: now,
      initialEntryMode: DatePickerEntryMode.calendar,
      initialDatePickerMode: current == null
          ? DatePickerMode
                .year // jump to the year first
          : DatePickerMode.day,
    );
    if (picked != null) {
      controller.text = '${picked.day}/${picked.month}/${picked.year}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.datetime,
      decoration: InputDecoration(
        labelText: label,
        hintText: tr(
          'dd/mm/yyyy, or just the year',
          'hh/bb/tttt, atau tahun sahaja',
        ),
        suffixIcon: IconButton(
          tooltip: tr('Calendar', 'Kalendar'),
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: () => _pick(context),
        ),
      ),
      validator: validator,
    );
  }
}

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
  final formKey = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text('${a.name} & ${b.name}'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateField(
                controller: date,
                label: tr('Date of marriage', 'Tarikh berkahwin'),
                validator: (v) {
                  try {
                    parseDateInput(v ?? '');
                    return null;
                  } on FormatException {
                    return tr('Not a date', 'Bukan tarikh');
                  }
                },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Divorced', 'Bercerai')),
                value: divorced,
                onChanged: (v) => setState(() => divorced = v!),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, 'unlink'),
            child: Text(tr('Not a couple', 'Bukan pasangan')),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(c, 'save');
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
