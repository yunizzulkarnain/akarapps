import 'package:material_ui/material_ui.dart';

import '../../../app/lang.dart';
import '../cloud/cash_cloud.dart';

/// Talk over one spending pattern with an AI (Workers AI in our own
/// Cloudflare account). Only the pattern summary is sent, never account
/// numbers; nothing is kept after the screen closes.
class AiChatScreen extends StatefulWidget {
  final String title;
  final String context; // Pattern.summaryForAi
  const AiChatScreen({super.key, required this.title, required this.context});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _messages = <Map<String, String>>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  int? _left;

  List<String> get _starters => [
    tr('Why does this keep happening?', 'Kenapa ini selalu berlaku?'),
    tr('How could I cut this by half?', 'Macam mana nak kurangkan separuh?'),
    tr('Give me 3 alternatives.', 'Beri 3 alternatif.'),
    tr('Is this normal for a family?', 'Normal ke untuk keluarga?'),
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _messages.add({'role': 'user', 'content': q});
      _busy = true;
      _input.clear();
    });
    _toEnd();
    try {
      final cloud = CashCloud.instance;
      await cloud.load();
      if (!cloud.loggedIn) {
        throw Exception(
          tr(
            'Sign in under Cloud & Sync first.',
            'Log masuk di Awan & Sync dahulu.',
          ),
        );
      }
      final (reply, left) = await cloud.api.aiChat(widget.context, _messages);
      setState(() {
        _messages.add({'role': 'assistant', 'content': reply});
        _left = left;
      });
    } catch (e) {
      setState(() {
        _messages.removeLast();
        _input.text = q;
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              _left == null
                  ? tr(
                      'Only this pattern\'s numbers are shared.',
                      'Hanya nombor corak ini dikongsi.',
                    )
                  : tr(
                      '$_left chats left today',
                      '$_left sembang lagi hari ini',
                    ),
              style: theme.textTheme.labelSmall,
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(12),
              children: [
                if (_messages.isEmpty) ...[
                  Text(
                    tr(
                      'Ask anything about this habit: why it repeats, what to try instead.',
                      'Tanya apa sahaja tentang tabiat ini: kenapa berulang, apa nak cuba.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _starters)
                        ActionChip(label: Text(s), onPressed: () => _send(s)),
                    ],
                  ),
                ],
                for (final m in _messages) _bubble(m, theme),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: InputDecoration(
                      hintText: tr('Type a question', 'Tulis soalan'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _busy ? null : () => _send(_input.text),
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(Map<String, String> m, ThemeData theme) {
    final mine = m['role'] == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: mine
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SelectableText(m['content'] ?? ''),
      ),
    );
  }
}
