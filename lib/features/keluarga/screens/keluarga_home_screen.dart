import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../app/look.dart';

import '../../../app/lang.dart';
import '../../../app/language_picker.dart';
import '../../cash/cloud/google_button.dart';
import '../cloud/keluarga_api.dart';
import '../cloud/keluarga_cloud.dart';
import '../models/family_tree.dart';
import 'members_view.dart';
import 'person_edit_screen.dart';
import 'sharing_screen.dart';
import 'stats_view.dart';
import 'tree_view.dart';

/// AkarKeluarga: build the family tree together. Sign in with Google,
/// pick (or start) a tree, then Tree / Family / Stats tabs.
class KeluargaHomeScreen extends StatefulWidget {
  const KeluargaHomeScreen({super.key});

  @override
  State<KeluargaHomeScreen> createState() => _KeluargaHomeScreenState();
}

class _KeluargaHomeScreenState extends State<KeluargaHomeScreen> {
  final cloud = KeluargaCloud.instance;
  bool _ready = false;
  int _tab = 0;
  final _treeKey = GlobalKey<TreeViewState>();

  @override
  void initState() {
    super.initState();
    () async {
      await cloud.prepareGoogle().catchError((_) {});
      await cloud.load();
      if (mounted) setState(() => _ready = true);
    }();
  }

  void _showInTree(Person p) {
    setState(() => _tab = 0);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _treeKey.currentState?.focusOn(p),
    );
  }

  Future<void> _go(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _snack(Object e) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));

  Future<String?> _askName(String title, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: tr('Name of the tree', 'Nama salasilah'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(tr('OK', 'OK')),
          ),
        ],
      ),
    );
  }

  Future<void> _newTree() async {
    final name = await _askName(
      tr('New family tree', 'Salasilah baru'),
      tr('Our family', 'Keluarga kami'),
    );
    if (name == null || name.isEmpty) return;
    try {
      await cloud.createTree(name);
    } catch (e) {
      _snack(e);
    }
  }

  Future<void> _rename() async {
    final name = await _askName(
      tr('Rename tree', 'Tukar nama salasilah'),
      cloud.store.treeName,
    );
    if (name == null || name.isEmpty) return;
    try {
      await cloud.api.renameTree(cloud.store.treeId!, name);
      cloud.store.treeName = name;
      await cloud.refreshTrees();
    } catch (e) {
      _snack(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: cloud.changed,
      builder: (context, _, _) => ValueListenableBuilder(
        valueListenable: cloud.store.changes,
        builder: (context, _, _) => _page(context),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final store = cloud.store;
    final open = _ready && cloud.loggedIn && store.treeId != null;
    final hasPeople = open && !store.tree.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(open ? store.treeName : 'AkarKeluarga'),
            if (open)
              ValueListenableBuilder(
                valueListenable: cloud.status,
                builder: (context, s, _) =>
                    Text(s, style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
        actions: [
          if (open)
            IconButton(
              tooltip: tr('Family members', 'Ahli keluarga'),
              icon: const Icon(Icons.group_outlined),
              onPressed: () => _go(const SharingScreen()),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'sync':
                  await cloud.syncNow();
                case 'switch':
                  cloud.closeTree();
                  await cloud.refreshTrees();
                case 'rename':
                  await _rename();
                case 'lang':
                  if (context.mounted) await pickLanguage(context);
                case 'out':
                  await cloud.signOut();
              }
            },
            itemBuilder: (_) => [
              if (open) ...[
                PopupMenuItem(
                  value: 'sync',
                  child: Text(tr('Sync now', 'Sync sekarang')),
                ),
                PopupMenuItem(
                  value: 'switch',
                  child: Text(tr('Other trees', 'Salasilah lain')),
                ),
                if (store.isOwner)
                  PopupMenuItem(
                    value: 'rename',
                    child: Text(tr('Rename tree', 'Tukar nama salasilah')),
                  ),
              ],
              PopupMenuItem(
                value: 'lang',
                child: Text(tr('Language', 'Bahasa')),
              ),
              if (cloud.loggedIn)
                PopupMenuItem(
                  value: 'out',
                  child: Text(tr('Sign out', 'Log keluar')),
                ),
            ],
          ),
        ],
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : !cloud.loggedIn
          ? _signIn(context)
          : store.treeId == null
          ? _treeList(context)
          : !hasPeople
          ? _start(context)
          : IndexedStack(
              index: _tab,
              children: [
                TreeView(key: _treeKey),
                MembersView(onShowInTree: _showInTree),
                StatsView(onShowInTree: _showInTree),
              ],
            ),
      floatingActionButton: hasPeople && _tab == 1
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: Text(tr('Add person', 'Tambah orang')),
              onPressed: () => showPersonForm(context),
            )
          : null,
      bottomNavigationBar: hasPeople
          ? NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.account_tree_outlined),
                  label: tr('Tree', 'Pokok'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.people_outline),
                  label: tr('Family', 'Ahli'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.bar_chart),
                  label: tr('Stats', 'Statistik'),
                ),
              ],
            )
          : null,
    );
  }

  /// Big icon set into a sunk circle, a title and a short line, centred
  /// (the Slate look; plain on Wood).
  Widget _hero(IconData icon, String title, String text) {
    final theme = Theme.of(context);
    final look = AppLook.of(context);
    return Column(
      children: [
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: look.sunken
                ? look.sunkFill
                : theme.colorScheme.surfaceContainerHigh,
            border: Border.all(
              color: look.sunken ? look.sunkEdge : Colors.transparent,
            ),
          ),
          child: CustomPaint(
            foregroundPainter: look.sunken
                ? const InsetShadowPainter(radius: 56)
                : null,
            child: Icon(icon, size: 52, color: theme.colorScheme.primary),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _signIn(BuildContext context) {
    final theme = Theme.of(context);
    Widget point(IconData icon, Color color, String text) => ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.18),
        foregroundColor: color,
        child: Icon(icon, size: 20),
      ),
      title: Text(text),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
      children: [
        _hero(
          Icons.diversity_3,
          tr(
            'Build your family tree together',
            'Bina salasilah keluarga bersama',
          ),
          tr(
            'Sign in with Google to start.',
            'Log masuk dengan Google untuk mula.',
          ),
        ),
        const SizedBox(height: 24),
        SunkCard(
          child: Column(
            children: [
              point(
                Icons.cloud_done_outlined,
                theme.colorScheme.primary,
                tr(
                  'Saved in the cloud: the same tree on your phone and the web',
                  'Disimpan di awan: salasilah sama di telefon dan web',
                ),
              ),
              point(
                Icons.group_add_outlined,
                theme.colorScheme.secondary,
                tr(
                  'Invite family by Gmail; they can add and edit too',
                  'Jemput keluarga melalui Gmail; mereka boleh tambah dan ubah',
                ),
              ),
              point(
                Icons.cake_outlined,
                theme.colorScheme.tertiary,
                tr(
                  'Birthdays on your home screen widget',
                  'Hari jadi di widget skrin utama',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Center(
          child: kIsWeb
              ? googleWebButton()
              : SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.login),
                    label: Text(
                      tr('Sign in with Google', 'Log masuk dengan Google'),
                    ),
                    onPressed: () async {
                      try {
                        await cloud.signIn();
                      } catch (e) {
                        _snack(e);
                      }
                    },
                  ),
                ),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: cloud.status,
          builder: (context, s, _) => Text(
            s,
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
      ],
    );
  }

  Widget _treeList(BuildContext context) {
    final theme = Theme.of(context);
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    Widget treeTile(TreeInfo t) {
      final mine = t.role == 'owner';
      final color = mine
          ? theme.colorScheme.primary
          : theme.colorScheme.secondary;
      return ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.18),
          foregroundColor: color,
          child: const Icon(Icons.account_tree_outlined, size: 20),
        ),
        title: Text(t.name),
        subtitle: Text(
          mine
              ? tr('Yours', 'Milik anda')
              : tr('Shared by ${t.owner}', 'Dikongsi oleh ${t.owner}'),
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => cloud.openTree(t),
      );
    }

    final mine = cloud.trees.where((t) => t.role == 'owner').toList();
    final shared = cloud.trees.where((t) => t.role != 'owner').toList();
    return RefreshIndicator(
      onRefresh: cloud.refreshTrees,
      // Slate look, like AkarCash: purple headers, trees grouped in sunk
      // cards, a full-width button, and a note card at the bottom.
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (cloud.trees.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: _hero(
                Icons.account_tree_outlined,
                tr('No family tree yet', 'Belum ada salasilah'),
                tr(
                  'Start your own, or ask family to invite you.',
                  'Mula sendiri, atau minta keluarga jemput anda.',
                ),
              ),
            ),
          if (mine.isNotEmpty) ...[
            header(tr('Your trees', 'Salasilah anda')),
            SunkCard(
              child: Column(children: [for (final t in mine) treeTile(t)]),
            ),
          ],
          if (shared.isNotEmpty) ...[
            header(tr('Shared with you', 'Dikongsi dengan anda')),
            SunkCard(
              child: Column(children: [for (final t in shared) treeTile(t)]),
            ),
          ],
          const SizedBox(height: 20),
          Padding(
            // Same width as the cards above.
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(tr('Start a new tree', 'Mula salasilah baru')),
              onPressed: _newTree,
            ),
          ),
          const SizedBox(height: 20),
          SunkCard(
            child: ListTile(
              leading: Icon(
                Icons.mail_outline,
                color: theme.colorScheme.tertiary,
              ),
              title: Text(
                tr(
                  'Joining your family\'s tree?',
                  'Mahu sertai salasilah keluarga?',
                ),
              ),
              subtitle: Text(
                tr(
                  'Ask the owner to invite ${cloud.email}, then pull down to refresh.',
                  'Minta pemilik jemput ${cloud.email}, kemudian tarik ke bawah untuk muat semula.',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _start(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
      children: [
        _hero(
          Icons.person_add_alt,
          tr('Start with yourself', 'Mula dengan diri anda'),
          tr(
            'Then add your parents, brothers and sisters, and keep going up the tree.',
            'Kemudian tambah ibu bapa, adik-beradik, dan terus naik ke atas salasilah.',
          ),
        ),
        const SizedBox(height: 28),
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: Text(tr('Add yourself', 'Tambah diri anda')),
          onPressed: () => showPersonForm(context, isMe: true),
        ),
      ],
    );
  }
}
