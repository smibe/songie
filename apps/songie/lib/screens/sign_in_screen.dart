import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/songie_auth_service.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({required this.authService, super.key});

  final SongieAuthService authService;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailController = TextEditingController();
  bool _busy = false;
  bool _linkSent = false;
  bool _forceRequestLink = false;
  String? _message;
  String? _error;

  bool get _completingLink =>
      !_forceRequestLink && widget.authService.isEmailSignInLink;

  @override
  void initState() {
    super.initState();
    _loadPendingEmail();
  }

  Future<void> _loadPendingEmail() async {
    final email = await widget.authService.loadPendingEmail();
    if (!mounted || email == null || _emailController.text.isNotEmpty) return;
    _emailController.text = email;
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _sendLink() async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });

    try {
      await widget.authService.sendSignInLink(_emailController.text);
      if (!mounted) return;
      setState(() {
        _linkSent = true;
        _message =
            'Wir haben dir einen Anmeldelink geschickt. Öffne ihn in diesem Browser, um die Anmeldung abzuschließen.';
      });
    } on FirebaseAuthException catch (error) {
      _showError(_friendlyAuthError(error));
    } on FormatException catch (error) {
      _showError(error.message.toString());
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeLink() async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });

    try {
      await widget.authService.completeSignIn(_emailController.text);
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'invalid-action-code' ||
          error.code == 'expired-action-code') {
        setState(() {
          _forceRequestLink = true;
          _linkSent = false;
        });
      }
      _showError(_friendlyAuthError(error));
    } on FormatException catch (error) {
      _showError(error.message.toString());
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _error = message);
  }

  String _friendlyAuthError(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-email' => 'Bitte gib eine gültige E-Mail-Adresse ein.',
      'invalid-action-code' || 'expired-action-code' =>
        'Dieser Anmeldelink ist ungültig oder abgelaufen. Fordere einen neuen Link an.',
      'user-disabled' => 'Dieses Konto wurde deaktiviert.',
      'too-many-requests' => 'Zu viele Versuche. Bitte versuche es später erneut.',
      'unauthorized-continue-uri' || 'unauthorized-domain' =>
        'Die Songie-Domain ist in den Firebase-Authentifizierungseinstellungen nicht freigegeben.',
      _ => error.message ?? 'Die Anmeldung ist fehlgeschlagen. Bitte versuche es erneut.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final completingLink = _completingLink;

    return Scaffold(
      appBar: AppBar(title: const Text('Bei Songie anmelden')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                completingLink ? 'Anmeldung abschließen' : 'Ohne Passwort anmelden',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(
                completingLink
                    ? 'Gib die E-Mail-Adresse ein, an die dieser Anmeldelink geschickt wurde.'
                    : 'Gib deine E-Mail-Adresse ein. Wir schicken dir einen einmalig verwendbaren Anmeldelink.',
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _emailController,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'E-Mail-Adresse',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) {
                  if (_busy) return;
                  if (completingLink) {
                    _completeLink();
                  } else {
                    _sendLink();
                  }
                },
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_message != null) ...[
                Text(_message!),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _busy
                    ? null
                    : completingLink
                        ? _completeLink
                        : _sendLink,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        completingLink
                            ? 'Anmeldung abschließen'
                            : 'Anmeldelink senden',
                      ),
              ),
              if (_forceRequestLink && _error != null) ...[
                const SizedBox(height: 8),
                const Text(
                  'Der bisherige Link wurde bereits verwendet oder ist abgelaufen. Fordere einen neuen Link an und öffne die neueste E-Mail.',
                ),
              ],
              if (_linkSent && !completingLink) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => setState(() {
                    _linkSent = false;
                    _message = null;
                    _error = null;
                  }),
                  child: const Text('Andere E-Mail-Adresse verwenden'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
