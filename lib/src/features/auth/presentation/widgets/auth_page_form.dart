part of '../pages/auth_page.dart';

extension _AuthPageForm on _AuthPageState {
  Widget _buildSocialButtons(BuildContext context) {
    final l = S.of(context);
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final height = 48 * scale;
    final ios = theme.platform == TargetPlatform.iOS;
    final googleButton = OutlinedButton.icon(
      onPressed: _isSubmitting ? null : _continueWithGoogle,
      style: OutlinedButton.styleFrom(
        minimumSize: Size.fromHeight(height),
        padding: EdgeInsets.symmetric(horizontal: ios ? 16 : 12, vertical: 12),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1F1F),
        side: const BorderSide(color: Color(0xFF747775)),
        shape: const StadiumBorder(),
        iconAlignment: IconAlignment.start,
        textStyle: const TextStyle(
          fontFamily: 'Google Sans',
          fontSize: 14,
          fontWeight: FontWeight.w500,
          height: 20 / 14,
        ),
      ),
      icon: Padding(
        padding: EdgeInsets.only(right: ios ? 4 : 2),
        child: const GoogleLogo(),
      ),
      label: Text(l.continueWithGoogle),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        googleButton,
        if (_shouldShowAppleButton) ...[
          const SizedBox(height: 12),
          // Scale the whole provider control so its text remains readable while
          // keeping the logo proportions and sufficient height at large text.
          MediaQuery.withNoTextScaling(
            child: SignInWithAppleButton(
              onPressed: _isSubmitting ? null : _continueWithApple,
              text: l.continueWithApple,
              height: height,
              style: theme.brightness == Brightness.dark
                  ? SignInWithAppleButtonStyle.white
                  : SignInWithAppleButtonStyle.black,
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ],
        if (_socialInProgress != null) ...[
          const SizedBox(height: 12),
          Semantics(
            label: l.loading,
            liveRegion: true,
            child: const ExcludeSemantics(child: LinearProgressIndicator()),
          ),
        ],
      ],
    );
  }

  Widget _buildAuthForm(BuildContext context, double padding) {
    final l10n = S.of(context);
    final theme = Theme.of(context);
    final toggleBackground = theme.fiestaaaMutedSurface;
    final toggleBorder = theme.fiestaaaSoftBorder;
    final toggleInactive = theme.fiestaaaMutedText;
    final dividerColor = theme.fiestaaaSoftBorder;
    final dividerText = theme.fiestaaaSubtleText;
    return Padding(
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isSubmitting) const LinearProgressIndicator(),
          if (_isSubmitting) const SizedBox(height: 12),
          if (!_isCompletingRegistration) ...[
            Container(
              decoration: BoxDecoration(
                color: toggleBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: toggleBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _isLoginMode
                          ? null
                          : () => _toggleMode(AuthMode.login),
                      icon: const Icon(Icons.login),
                      label: Text(l10n.login),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                        disabledForegroundColor: Theme.of(context)
                            .colorScheme
                            .primary,
                        foregroundColor: _isLoginMode
                            ? FiestaaaPalette.primary
                            : toggleInactive,
                        backgroundColor: _isLoginMode
                            ? FiestaaaPalette.primary.withValues(alpha: 0.12)
                            : Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _isRegisterMode
                          ? null
                          : () => _toggleMode(AuthMode.register),
                      icon: const Icon(Icons.person_add_alt_1),
                      label: Text(l10n.register),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                        disabledForegroundColor: Theme.of(context)
                            .colorScheme
                            .primary,
                        foregroundColor: _isRegisterMode
                            ? FiestaaaPalette.primary
                            : toggleInactive,
                        backgroundColor: _isRegisterMode
                            ? FiestaaaPalette.primary.withValues(alpha: 0.12)
                            : Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
          ],
          Text(
            _titleForMode(l10n),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _subtitleForMode(l10n),
            style: theme.textTheme.bodyMedium?.copyWith(color: dividerText),
          ),
          const SizedBox(height: 24),
          Form(
            key: _formKey,
            child: Column(
              children: [
                if (!_isCompletingRegistration)
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: _isLoginMode
                          ? l10n.emailOrIdentifier
                          : l10n.email,
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isEmpty) {
                        return _isLoginMode
                            ? l10n.pleaseEnterIdentifierLogin
                            : l10n.pleaseEnterEmail;
                      }
                      if (_isLoginMode) {
                        return null;
                      }
                      if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(email)) {
                        return l10n.invalidEmail;
                      }
                      return null;
                    },
                  ),
                if (_mode == AuthMode.completeRegistration) ...[
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _handleController,
                    decoration: InputDecoration(
                      labelText: l10n.identifierPublicOptional,
                      helperText: l10n.identifierAutoGenerated,
                      prefixIcon: const Icon(Icons.tag),
                    ),
                    validator: (value) {
                      final handle = value?.trim() ?? '';
                      if (handle.isEmpty) return null;
                      if (!RegExp(r'^[a-z0-9._-]{4,32}$').hasMatch(handle)) {
                        return l10n.identifierFormat;
                      }
                      return null;
                    },
                  ),
                ],
                if (!_isRegisterMode) ...[
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: l10n.password,
                      prefixIcon: const Icon(Icons.lock_outline),
                      helperText: _mode == AuthMode.completeRegistration
                          ? l10n.passwordHelperText
                          : null,
                      suffixIcon: IconButton(
                        tooltip: betaText(
                          context,
                          'Afficher ou masquer le mot de passe',
                          'Show or hide password',
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () {
                          _updateState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                    ),
                    validator: _validatePasswordForCurrentMode,
                  ),
                ],
                if (_mode == AuthMode.completeRegistration) ...[
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirm,
                    decoration: InputDecoration(
                      labelText: l10n.confirmPassword,
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: betaText(
                          context,
                          'Afficher ou masquer le mot de passe',
                          'Show or hide password',
                        ),
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () {
                          _updateState(() {
                            _obscureConfirm = !_obscureConfirm;
                          });
                        },
                      ),
                    ),
                    validator: (value) {
                      if (value != _passwordController.text) {
                        return l10n.passwordsDoNotMatch;
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(Colors.white),
                            ),
                          )
                        : Text(
                            _submitLabelForMode(l10n),
                            style: const TextStyle(fontSize: 16),
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (!_isCompletingRegistration) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: Divider(color: dividerColor)),
                Flexible(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      l10n.orContinueWith,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: dividerText, fontSize: 13),
                    ),
                  ),
                ),
                Expanded(child: Divider(color: dividerColor)),
              ],
            ),
            const SizedBox(height: 16),
            _buildSocialButtons(context),
            if (kIsWeb && _isLoginMode) ...[
              const SizedBox(height: 12),
              Text(l10n.linkRecovery, textAlign: TextAlign.center),
            ],
            const BetaLinks(recovery: true),
            const SizedBox(height: 20),
            _buildAlphaBanner(compact: false),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
