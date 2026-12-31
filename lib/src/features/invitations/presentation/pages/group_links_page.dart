import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:fiestaaa_front/src/features/beta_pages.dart';
import 'package:fiestaaa_front/src/features/invitations/data/group_links_api.dart';
import 'package:fiestaaa_front/src/theme/fiestaaa_theme.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

class GroupLinksPage extends StatefulWidget {
  const GroupLinksPage({
    super.key,
    required this.session,
    required this.eventId,
    required this.date,
    required this.creationEnabled,
  });
  final SessionData session;
  final int eventId;
  final DateTime date;
  final bool creationEnabled;
  @override
  State<GroupLinksPage> createState() => _GroupLinksPageState();
}

class _GroupLinksPageState extends State<GroupLinksPage> {
  late final _api = GroupLinksApi(widget.session, widget.eventId);
  final _label = TextEditingController();
  final _capacity = TextEditingController(text: '10');
  final _hours = TextEditingController(text: '48');
  GroupStatus? _status;
  List<GuestReply> _replies = [];
  bool _busy = false, _approved = false, _failed = false;
  Uri? _link;
  String? _notice;
  String get _date => DateFormat('yyyy-MM-dd', 'en').format(widget.date);
  String t(String fr, String en) => betaText(context, fr, en);

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  @override
  void dispose() {
    _api.dispose();
    _label.dispose();
    _capacity.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final status = await _api.status();
    final responses = status == null ? <GuestReply>[] : await _api.replies();
    if (!mounted) return;
    _status = status;
    _replies = responses;
    _approved = false;
    if (status != null) {
      _label.text = status.label;
      _capacity.text = status.capacity.toString();
    }
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _notice = null;
    });
    try {
      await task();
    } catch (_) {
      if (!mounted) return;
      _failed = true;
      _replies = [];
      _status = null;
      _link = null;
      _approved = false;
      _label.clear();
      _notice = t(
        'Action non confirmée. Vérifiez le compte et actualisez. Si la création a perdu sa réponse, remplacez le lien. Vérifiez aussi les places occupées et la date.',
        'Action unconfirmed. Check the account and refresh. If creation lost its response, replace the link. Check occupied places and the date too.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final label = _label.text.trim();
    final capacity = int.tryParse(_capacity.text) ?? 0;
    final hours = int.tryParse(_hours.text) ?? 0;
    if (label.isEmpty ||
        label.runes.length > 80 ||
        capacity < 1 ||
        capacity > 500 ||
        capacity < (_status?.occupied ?? 0) ||
        hours < 1 ||
        hours > 720) {
      _notice = t(
        'Vérifiez le titre, la limite de places et la durée.',
        'Check the label, capacity and duration.',
      );
      return;
    }
    _link = null;
    final link = await _api.create(
      label: label,
      date: _date,
      capacity: capacity,
      hours: hours,
    );
    await _load();
    if (mounted && _status?.active == true) _link = link;
  }

  Future<void> _decide(GuestReply reply, bool confirm) async {
    final decision = confirm
        ? t('Confirmer', 'Confirm')
        : t('Écarter', 'Dismiss');
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$decision · ${reply.name}'),
        content: Text(
          t(
            'Décision définitive. Cette personne ne pourra plus modifier sa réponse. Aucun accès à l’événement ne lui sera accordé.',
            'This decision is final and ends editing. It does not grant event access.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Annuler', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(decision),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    await _api.review(reply, confirm: confirm);
    await _load();
  }

  Future<void> _copy() async {
    await _api.checkAccount();
    if (!mounted) return;
    try {
      await Clipboard.setData(ClipboardData(text: _link.toString()));
      if (mounted) _notice = t('Lien copié.', 'Link copied.');
    } on PlatformException {
      if (mounted) {
        _notice = t(
          'Copie impossible. Utilisez le QR ou autorisez le presse-papiers.',
          'Copy unavailable. Use the QR code or allow clipboard access.',
        );
      }
    }
  }

  Future<void> _qr() async {
    await _api.checkAccount();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(t('Invitation de groupe', 'Group invitation')),
        content: ExcludeSemantics(
          child: SizedBox.square(
            dimension: 240,
            child: QrImageView(
              data: _link.toString(),
              size: 240,
              backgroundColor: Colors.white,
              padding: const EdgeInsets.all(20),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Fermer', 'Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _revoke() async {
    _link = null;
    await _api.revoke();
    await _load();
  }

  Widget _button(String label, Future<void> Function() task) => OutlinedButton(
    onPressed: _busy ? null : () => _run(task),
    child: Text(label),
  );

  Widget _controls() {
    final status = _status;
    final approved = t(
      'Je publie ce titre et la date du $_date. Le lien précédent et ses corrections seront désactivés.',
      'I approve this label and the date $_date. Any previous link and its correction rights will stop.',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t(
            'Un lien transférable permet de répondre sans compte. Seuls le titre public et la date sont partagés. Ces réponses ne donnent pas accès à l’événement.',
            'Anyone with the link can reply without an account. Only the public label and date are shared. Replies do not grant event access.',
          ),
        ),
        if (status != null) ...[
          const SizedBox(height: 16),
          Text(
            '${status.label} · ${status.date}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${status.active ? t("Actif", "Active") : t("Inactif", "Inactive")} · ${status.occupied}/${status.capacity} · ${DateFormat.yMd().add_Hm().format(status.expires)}',
          ),
          _button(t('Révoquer le lien', 'Revoke link'), _revoke),
        ],
        if (_link != null) ...[
          Text(
            t(
              'Copiez le lien maintenant. Il ne sera plus visible après actualisation.',
              'Copy the link now. It cannot be retrieved after refresh.',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              _button(t('Copier le lien', 'Copy link'), _copy),
              _button(t('Afficher le QR', 'Show QR'), _qr),
            ],
          ),
        ],
        if (widget.creationEnabled && !_failed) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _label,
            enabled: !_busy,
            onChanged: (_) => setState(() => _approved = false),
            decoration: InputDecoration(
              labelText: t(
                'Titre public (1–80 caractères)',
                'Public label (1–80 characters)',
              ),
            ),
          ),
          TextField(
            controller: _capacity,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t(
                'Places pour les oui (1–500)',
                'Yes capacity (1–500)',
              ),
            ),
          ),
          TextField(
            controller: _hours,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t(
                'Durée maximale en heures (1–720)',
                'Maximum hours (1–720)',
              ),
            ),
          ),
          CheckboxListTile(
            value: _approved,
            onChanged: _busy
                ? null
                : (value) => setState(() => _approved = value == true),
            title: Text(approved),
            contentPadding: EdgeInsets.zero,
          ),
          FilledButton(
            onPressed: _busy || !_approved ? null : () => _run(_create),
            child: Text(
              status == null
                  ? t('Activer le partage', 'Enable sharing')
                  : t('Remplacer le lien', 'Replace link'),
            ),
          ),
        ],
        if (_busy) const LinearProgressIndicator(),
        if (_notice != null) Semantics(liveRegion: true, child: Text(_notice!)),
        _button(t('Actualiser', 'Refresh'), () async {
          _link = null;
          await _load();
        }),
        const SizedBox(height: 18),
        Text(
          t('Réponses non vérifiées', 'Unverified replies'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (!_busy && !_failed && _replies.isEmpty)
          Text(t('Aucune réponse', 'No replies')),
      ],
    );
  }

  Widget _reply(GuestReply reply) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(reply.name, style: Theme.of(context).textTheme.titleMedium),
          Text(reply.attending ? t('Oui', 'Yes') : t('Non', 'No')),
          if (reply.decision == 'pending')
            Wrap(
              spacing: 8,
              children: [
                _button(t('Confirmer', 'Confirm'), () => _decide(reply, true)),
                _button(t('Écarter', 'Dismiss'), () => _decide(reply, false)),
              ],
            )
          else
            Text(
              reply.decision == 'confirmed'
                  ? t('Confirmée', 'Confirmed')
                  : t('Écartée', 'Dismissed'),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Invitation de groupe', 'Group invitation'))),
    body: FiestaaaPageLayout(
      maxWidth: 680,
      child: ListView.builder(
        itemCount: _replies.length + 1,
        itemBuilder: (_, index) =>
            index == 0 ? _controls() : _reply(_replies[index - 1]),
      ),
    ),
  );
}
