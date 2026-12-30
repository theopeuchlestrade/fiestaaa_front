import 'package:fiestaaa_front/l10n/app_localizations.dart';
import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';
import 'package:material_ui/material_ui.dart';

class PasswordLinkPanel extends StatefulWidget {
  const PasswordLinkPanel({
    super.key,
    required this.publicId,
    required this.email,
    required this.onLinked,
  });
  final String publicId;
  final String email;
  final VoidCallback onLinked;

  @override
  State<PasswordLinkPanel> createState() => _PasswordLinkPanelState();
}

class _PasswordLinkPanelState extends State<PasswordLinkPanel> {
  final _api = AuthApi();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  PasswordAccess? _access;
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _api.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      final l = S.of(context);
      _error = switch (e.code) {
        'method_unavailable' => l.linkCollision,
        'recent_login_required' => l.linkReauthenticate,
        'invalid_or_expired_proof' => l.linkExpired,
        'weak_password' => l.passwordHelperText,
        'rate_limited' => l.linkThrottled,
        _ => l.linkUnavailable,
      };
    } catch (_) {
      if (mounted) _error = S.of(context).linkUnavailable;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request() => _run(() async {
    await _api.requestPasswordLink(widget.publicId);
    if (!mounted) return;
    _code.clear();
    _sent = true;
  });

  Future<void> _submit() => _run(() async {
    final l = S.of(context);
    if (!RegExp(r'^[0-9]{8}$').hasMatch(_code.text.trim())) {
      _error = l.linkCode;
      return;
    }
    if (_password.text.isEmpty || _password.text != _confirm.text) {
      _error = _password.text.isEmpty
          ? l.passwordRequired
          : l.passwordsDoNotMatch;
      return;
    }
    await _api.confirmPasswordLink(
      publicId: widget.publicId,
      code: _code.text.trim(),
      password: _password.text,
    );
    if (mounted) widget.onLinked();
  });

  @override
  Widget build(BuildContext context) {
    final l = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_access == null)
          OutlinedButton.icon(
            icon: const Icon(Icons.key),
            label: Text(l.linkTitle),
            onPressed: _busy
                ? null
                : () => _run(() async {
                    _access = await _api.passwordAccess();
                  }),
          )
        else if (_access == PasswordAccess.enabled)
          Text(l.linkEnabled)
        else if (_access == PasswordAccess.unavailable)
          Text(l.linkUnavailable)
        else ...[
          Text(l.linkExplanation),
          if (widget.email.toLowerCase().endsWith('@privaterelay.appleid.com'))
            Text(l.linkRelay),
          TextButton(
            onPressed: _busy ? null : _request,
            child: Text(l.linkSend),
          ),
          if (_sent) ...[
            Text(l.linkSent),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: InputDecoration(labelText: l.linkCode),
            ),
            TextField(
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: l.password,
                helperText: l.passwordHelperText,
                helperMaxLines: 3,
              ),
            ),
            TextField(
              controller: _confirm,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(labelText: l.confirmPassword),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(l.linkConfirm),
            ),
          ],
        ],
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
