import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../cloud/keluarga_cloud.dart';

/// Who can open and edit this tree. The owner invites family by their
/// Gmail address; they then sign in to AkarKeluarga with that account.
class SharingScreen extends StatefulWidget {
  const SharingScreen({super.key});

  @override
  State<SharingScreen> createState() => _SharingScreenState();
}

class _SharingScreenState extends State<SharingScreen> {
  final cloud = KeluargaCloud.instance;
  List<({String email, String role})>? _members;
  String? _error;

  String get _tree => cloud.store.treeId!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await cloud.api.members(_tree);
      setState(() {
        _members = m;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  Future<void> _invite() async {
    final c = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Invite family', 'Jemput keluarga')),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: tr('Their Gmail address', 'Alamat Gmail mereka'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(tr('Invite', 'Jemput')),
          ),
        ],
      ),
    );
    if (email == null || email.isEmpty) return;
    try {
      await cloud.api.invite(_tree, email);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _remove(String email) async {
    final leaving = email == cloud.email;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          leaving
              ? tr('Leave this tree?', 'Keluar dari salasilah ini?')
              : tr('Remove $email?', 'Buang $email?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Yes', 'Ya')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await cloud.api.removeMember(_tree, email);
    if (leaving) {
      cloud.closeTree();
      await cloud.refreshTrees();
      if (mounted) Navigator.pop(context);
    } else {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = cloud.store.isOwner;
    final members = _members;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Family members', 'Ahli keluarga'))),
      floatingActionButton: owner
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: Text(tr('Invite', 'Jemput')),
              onPressed: _invite,
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr(
                'Everyone here can see and edit "${cloud.store.treeName}". '
                    'To join, they open AkarKeluarga (app or akarapps.pages.dev/akar-keluarga) '
                    'and sign in with the Gmail address you invited.',
                'Semua di sini boleh lihat dan ubah "${cloud.store.treeName}". '
                    'Untuk sertai, mereka buka AkarKeluarga (aplikasi atau akarapps.pages.dev/akar-keluarga) '
                    'dan log masuk dengan Gmail yang dijemput.',
              ),
            ),
          ),
          if (_error != null)
            ListTile(
              leading: const Icon(Icons.cloud_off),
              title: Text(_error!),
            ),
          if (members == null && _error == null)
            const Center(child: CircularProgressIndicator()),
          for (final m in members ?? const <({String email, String role})>[])
            ListTile(
              leading: Icon(
                m.role == 'owner' ? Icons.star_outline : Icons.person_outline,
              ),
              title: Text(m.email),
              subtitle: Text(
                m.role == 'owner'
                    ? tr('Owner', 'Pemilik')
                    : tr('Can edit', 'Boleh ubah'),
              ),
              trailing: m.role != 'owner' && (owner || m.email == cloud.email)
                  ? IconButton(
                      tooltip: m.email == cloud.email
                          ? tr('Leave', 'Keluar')
                          : tr('Remove', 'Buang'),
                      icon: const Icon(Icons.close),
                      onPressed: () => _remove(m.email),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}
