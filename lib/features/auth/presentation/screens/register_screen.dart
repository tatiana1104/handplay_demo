import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/routing/route_names.dart';
import '../../../teams/data/club_repository.dart';
import '../../../teams/domain/models/club_model.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../widgets/club_account_registration_fields.dart';

/// Recopila los datos y el tipo de cuenta para crear un usuario.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _document = TextEditingController();
  final _clubName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  String _accountType = 'jugador';
  bool _showPassword = false;
  bool _showConfirmation = false;
  bool _lookingUpClub = false;
  ClubModel? _existingClub;
  String? _clubLookupError;

  @override
  void dispose() {
    _name.dispose();
    _document.dispose();
    _clubName.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _register(BuildContext context) {
    final missingEmail = _email.text.trim().isEmpty;
    final missingPersonDetails =
        _accountType == 'jugador' &&
        (_name.text.trim().isEmpty || _document.text.trim().isEmpty);
    if (missingEmail || missingPersonDetails) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Completa el correo electrónico y los datos personales requeridos.',
          ),
        ),
      );
      return;
    }
    if (_password.text != _confirmation.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Las contraseñas no coinciden.')),
      );
      return;
    }
    if (_accountType == 'club') {
      _registerClub();
      return;
    }
    context.read<AuthBloc>().add(
      AuthRegisterRequested(
        name: _name.text,
        documentNumber: _document.text,
        email: _email.text,
        password: _password.text,
        accountType: _accountType,
        clubName: _clubName.text.trim(),
      ),
    );
  }

  Future<void> _registerClub() async {
    setState(() {
      _lookingUpClub = true;
      _clubLookupError = null;
    });
    try {
      final club = await ClubRepository().findClubByEmail(_email.text);
      if (!mounted) return;
      if (club != null) _applyExistingClub(club);
      if (club == null && _clubName.text.trim().isEmpty) {
        setState(() => _lookingUpClub = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ingresa el nombre del club.')),
        );
        return;
      }
      if (_name.text.trim().isEmpty || _document.text.trim().isEmpty) {
        setState(() => _lookingUpClub = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Completa el nombre y documento del representante del club.',
            ),
          ),
        );
        return;
      }
      setState(() => _lookingUpClub = false);
      context.read<AuthBloc>().add(
        AuthRegisterRequested(
          name: _name.text,
          documentNumber: _document.text,
          email: _email.text,
          password: _password.text,
          accountType: 'club',
          clubName: club?.name ?? _clubName.text.trim(),
        ),
      );
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _lookingUpClub = false;
        _clubLookupError =
            'No se pudo consultar el club (${error.code}). Intenta nuevamente.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _lookingUpClub = false;
        _clubLookupError = error.toString();
      });
    }
  }

  void _applyExistingClub(ClubModel club) {
    setState(() {
      _existingClub = club;
      _clubLookupError = null;
      _clubName.text = club.name;
      if (club.coachName.trim().isNotEmpty) {
        _name.text = club.coachName;
      }
      if (club.coachDocument.trim().isNotEmpty) {
        _document.text = club.coachDocument;
      }
    });
  }

  Future<void> _searchExistingClub() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _clubLookupError = 'Ingresa el correo del club primero.');
      return;
    }
    _clearExistingClubValues();
    setState(() {
      _lookingUpClub = true;
      _clubLookupError = null;
      _existingClub = null;
    });
    try {
      final club = await ClubRepository().findClubByEmail(_email.text);
      if (!mounted) return;
      setState(() => _lookingUpClub = false);
      if (club == null) {
        setState(() {
          _clubLookupError =
              'No encontramos un club registrado con ese correo. Puedes continuar con el registro del club.';
        });
        return;
      }
      _applyExistingClub(club);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _lookingUpClub = false;
        _clubLookupError =
            'No se pudo consultar el club (${error.code}). Intenta nuevamente.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _lookingUpClub = false;
        _clubLookupError = error.toString();
      });
    }
  }

  void _onClubNameChanged(String _) {
    if (_existingClub == null) return;
    setState(() {
      _existingClub = null;
      _clubLookupError = null;
    });
  }

  void _onEmailChanged(String _) {
    if (_existingClub == null && _clubLookupError == null) return;
    _clearExistingClubValues();
    setState(() {
      _existingClub = null;
      _clubLookupError = null;
    });
  }

  void _clearExistingClubValues() {
    final club = _existingClub;
    if (club == null) return;
    if (_clubName.text == club.name) _clubName.clear();
    if (_name.text == club.coachName) _name.clear();
    if (_document.text == club.coachDocument) _document.clear();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthFailure) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.message)));
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          final loading = state is AuthLoading || _lookingUpClub;
          final isClubAccount = _accountType == 'club';
          return Scaffold(
            backgroundColor: colors.surface,
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: loading
                                ? null
                                : () => context.go(RouteNames.login),
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 18,
                            ),
                            label: const Text('Volver'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: Container(
                            width: 82,
                            height: 82,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              AppConstants.appLogoIcon,
                              size: 44,
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Crear cuenta',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isClubAccount
                              ? 'Crea una cuenta para tu club con el correo que utilizarás para iniciar sesión.'
                              : 'Crea tu cuenta de jugador para acceder a torneos y estadísticas.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 24),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'jugador',
                              label: Text('Jugador'),
                              icon: Icon(Icons.person_outline),
                            ),
                            ButtonSegment(
                              value: 'club',
                              label: Text('Club'),
                              icon: Icon(Icons.shield_outlined),
                            ),
                          ],
                          selected: {_accountType},
                          onSelectionChanged: loading
                              ? null
                              : (selection) => setState(
                                  () => _accountType = selection.first,
                                ),
                        ),
                        if (isClubAccount) ...[
                          const SizedBox(height: 18),
                          ClubAccountRegistrationFields(
                            clubNameController: _clubName,
                            lookupInProgress: _lookingUpClub,
                            existingClub: _existingClub,
                            lookupError: _clubLookupError,
                            onSearch: _searchExistingClub,
                            onClubNameChanged: _onClubNameChanged,
                          ),
                        ],
                        const SizedBox(height: 18),
                        TextField(
                          controller: _name,
                          enabled: !loading,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: isClubAccount
                                ? 'Nombre del representante'
                                : 'Nombre completo',
                          ),
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          controller: _document,
                          enabled: !loading,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: isClubAccount
                                ? 'Documento del representante'
                                : 'Número de documento',
                          ),
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          controller: _email,
                          enabled: !loading,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Correo electrónico de la cuenta',
                          ),
                          onChanged: _onEmailChanged,
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          controller: _password,
                          enabled: !loading,
                          obscureText: !_showPassword,
                          decoration: InputDecoration(
                            labelText: 'Contraseña',
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Ocultar contraseña'
                                  : 'Mostrar contraseña',
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          controller: _confirmation,
                          enabled: !loading,
                          obscureText: !_showConfirmation,
                          decoration: InputDecoration(
                            labelText: 'Confirmar contraseña',
                            suffixIcon: IconButton(
                              tooltip: _showConfirmation
                                  ? 'Ocultar contraseña'
                                  : 'Mostrar contraseña',
                              onPressed: () => setState(
                                () => _showConfirmation = !_showConfirmation,
                              ),
                              icon: Icon(
                                _showConfirmation
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: loading ? null : () => _register(context),
                          child: loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Crear cuenta'),
                        ),
                        const SizedBox(height: 18),
                        if (!isClubAccount)
                          OutlinedButton.icon(
                            onPressed: loading
                                ? null
                                : () => context.read<AuthBloc>().add(
                                    const AuthGoogleSignInRequested(),
                                  ),
                            icon: const Text(
                              'G',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            label: Text(AppConstants.googleButton),
                          ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '¿Ya tienes una cuenta?',
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                            TextButton(
                              onPressed: loading
                                  ? null
                                  : () => context.go(RouteNames.login),
                              child: const Text('Inicia sesión'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
