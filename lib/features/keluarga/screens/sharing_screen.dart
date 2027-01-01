import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../../../app/look.dart';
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

  Widget _memberTile(
    ({String email, String role}) m,
    bool owner,
    ThemeData theme,
  ) {
    final isOwner = m.role == 'owner';
    final you = m.email == cloud.email;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        foregroundColor: theme.colorScheme.primary,
        child: Text(m.email[0].toUpperCase()),
      ),
      title: Text(m.email, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          isOwner ? tr('Owner', 'Pemilik') : tr('Can edit', 'Boleh ubah'),
          if (you) tr('you', 'anda'),
        ].join(' · '),
      ),
      trailing: !isOwner && (owner || you)
          ? IconButton(
              tooltip: you ? tr('Leave', 'Keluar') : tr('Remove', 'Buang'),
              icon: Icon(you ? Icons.logout : Icons.close),
              onPressed: () => _remove(m.email),
            )
          : isOwner
          ? Icon(Icons.star, color: theme.colorScheme.tertiary)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
      // Slate look, like AkarCash: a note card, then the members grouped
      // in one sunk card.
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          SunkCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.group_add_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr(
                        'Everyone here can see and edit "${cloud.store.treeName}". '
                            'To join, they open AkarKeluarga (app or akarapps.pages.dev/akar-keluarga) '
                            'and sign in with the Gmail address you invited.',
                        'Semua di sini boleh lihat dan ubah "${cloud.store.treeName}". '
                            'Untuk sertai, mereka buka AkarKeluarga (aplikasi atau akarapps.pages.dev/akar-keluarga) '
                            'dan log masuk dengan Gmail yang dijemput.',
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            ListTile(
              leading: const Icon(Icons.cloud_off),
              title: Text(_error!),
            ),
          if (members == null && _error == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (members != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
              child: Text(
                tr('${members.length} members', '${members.length} ahli'),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            SunkCard(
              child: Column(
                children: [
                  for (final m in members) _memberTile(m, owner, theme),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
