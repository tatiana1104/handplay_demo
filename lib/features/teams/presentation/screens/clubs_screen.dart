import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../data/club_repository.dart';
import '../../domain/models/club_model.dart';
import 'club_detail_screen.dart';

class ClubsScreen extends StatefulWidget {
  const ClubsScreen({super.key});

  @override
  State<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends State<ClubsScreen> {
  final _repository = ClubRepository();
  bool _savingClub = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Clubes de la liga')),
      bottomNavigationBar: const AppBottomNavigationBar(
        selectedIndex: 2,
        isAuthenticated: true,
        isAdmin: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editClub(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo club'),
      ),
      body: StreamBuilder<List<ClubModel>>(
        stream: _repository.watchClubs(),
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(
              child: Text('No se pudieron cargar los clubes.'),
            );
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          final clubs = snapshot.data!;
          if (clubs.isEmpty)
            return const Center(
              child: Text('Todavía no hay clubes registrados.'),
            );
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: clubs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final club = clubs[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.groups_outlined),
                  ),
                  title: Text(club.name),
                  subtitle: const Text('Ver equipos, jugadores y entrenadores'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ClubDetailScreen(club: club),
                    ),
                  ),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Acciones del club',
                    onSelected: (action) => action == 'edit'
                        ? _editClub(club: club)
                        : _deleteClub(club),
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Editar'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete_outline),
                          title: Text('Eliminar'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editClub({ClubModel? club}) async {
    final result = await Navigator.of(context)
        .push<
          ({
            String name,
            String email,
            String representativeName,
            String representativeDocument,
            String representativeEmail,
            String coachName,
            String coachDocument,
            String coachEmail,
            String assistantName,
            String assistantDocument,
            String assistantEmail,
          })
        >(MaterialPageRoute(builder: (_) => _ClubEditScreen(club: club)));
    final name = result?.name;
    if (name == null || !mounted || _savingClub) return;
    setState(() => _savingClub = true);
    try {
      final clubs = await _repository.watchClubs().first;
      if (!mounted) return;
      final duplicate = clubs.any(
        (item) =>
            item.id != club?.id &&
            item.name.trim().toLowerCase() == name.toLowerCase(),
      );
      if (duplicate) {
        _showMessage('Ya existe un club con ese nombre.');
        return;
      }
      if (club == null) {
        final userId = FirebaseAuth.instance.currentUser?.uid;
        if (userId == null) {
          _showMessage('Inicia sesión como administrador para crear un club.');
          return;
        }
        await _repository.createClub(
          name: name,
          email: result?.email ?? '',
          createdBy: userId,
          representativeName: result?.representativeName ?? '',
          representativeDocument: result?.representativeDocument ?? '',
          representativeEmail: result?.representativeEmail ?? '',
          coachName: result?.coachName ?? '',
          coachDocument: result?.coachDocument ?? '',
          coachEmail: result?.coachEmail ?? '',
          assistantName: result?.assistantName ?? '',
          assistantDocument: result?.assistantDocument ?? '',
          assistantEmail: result?.assistantEmail ?? '',
        );
      } else {
        await _repository.updateClub(
          ClubModel(
            id: club.id,
            name: name,
            email: result?.email ?? '',
            representativeName: result?.representativeName ?? '',
            representativeDocument: result?.representativeDocument ?? '',
            representativeEmail: result?.representativeEmail ?? '',
            coachName: result?.coachName ?? '',
            coachDocument: result?.coachDocument ?? '',
            coachEmail: result?.coachEmail ?? '',
            assistantName: result?.assistantName ?? '',
            assistantDocument: result?.assistantDocument ?? '',
            assistantEmail: result?.assistantEmail ?? '',
          ),
        );
      }
      if (mounted)
        _showMessage(club == null ? 'Club registrado.' : 'Club actualizado.');
    } on FirebaseException catch (error) {
      if (mounted) _showMessage('No se pudo guardar el club (${error.code}).');
    } finally {
      if (mounted) setState(() => _savingClub = false);
    }
  }

  Future<void> _deleteClub(ClubModel club) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar club'),
        content: Text('¿Eliminar "${club.name}" del catálogo de clubes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _repository.deleteClub(club.id);
      if (mounted) _showMessage('Club eliminado.');
    } on FirebaseException catch (error) {
      if (mounted) _showMessage('No se pudo eliminar el club (${error.code}).');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });
  }
}

class _ClubEditScreen extends StatefulWidget {
  const _ClubEditScreen({this.club});
  final ClubModel? club;

  @override
  State<_ClubEditScreen> createState() => _ClubEditScreenState();
}

class _ClubEditScreenState extends State<_ClubEditScreen> {
  late final TextEditingController _controller;
  late final TextEditingController _email;
  late final TextEditingController _representativeName;
  late final TextEditingController _representativeDocument;
  late final TextEditingController _representativeEmail;
  late final TextEditingController _coachName;
  late final TextEditingController _coachDocument;
  late final TextEditingController _coachEmail;
  late final TextEditingController _assistantName;
  late final TextEditingController _assistantDocument;
  late final TextEditingController _assistantEmail;
  final _formKey = GlobalKey<FormState>();
  final _repository = ClubRepository();
  bool _searchingCoach = false;
  bool _searchingAssistant = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.club?.name ?? '');
    _email = TextEditingController(text: widget.club?.email ?? '');
    _representativeName = TextEditingController(
      text: widget.club?.representativeName ?? '',
    );
    _representativeDocument = TextEditingController(
      text: widget.club?.representativeDocument ?? '',
    );
    _representativeEmail = TextEditingController(
      text: widget.club?.representativeEmail ?? '',
    );
    _coachName = TextEditingController(text: widget.club?.coachName ?? '');
    _coachDocument = TextEditingController(
      text: widget.club?.coachDocument ?? '',
    );
    _coachEmail = TextEditingController(text: widget.club?.coachEmail ?? '');
    _assistantName = TextEditingController(
      text: widget.club?.assistantName ?? '',
    );
    _assistantDocument = TextEditingController(
      text: widget.club?.assistantDocument ?? '',
    );
    _assistantEmail = TextEditingController(
      text: widget.club?.assistantEmail ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _email.dispose();
    _representativeName.dispose();
    _representativeDocument.dispose();
    _representativeEmail.dispose();
    _coachName.dispose();
    _coachDocument.dispose();
    _coachEmail.dispose();
    _assistantName.dispose();
    _assistantDocument.dispose();
    _assistantEmail.dispose();
    super.dispose();
  }

  Future<void> _lookup({required bool coach}) async {
    final document = (coach ? _coachDocument : _assistantDocument).text.trim();
    if (document.isEmpty) return;
    setState(() => coach ? _searchingCoach = true : _searchingAssistant = true);
    try {
      final data = await _repository.findPersonByDocument(document);
      if (!mounted) return;
      if (data == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se encontró una persona con ese documento.'),
          ),
        );
        return;
      }
      (coach ? _coachName : _assistantName).text =
          data['displayName']?.toString() ??
          data['nombre']?.toString() ??
          data['name']?.toString() ??
          data['fullName']?.toString() ??
          '';
      (coach ? _coachEmail : _assistantEmail).text =
          data['email']?.toString() ??
          data['correo']?.toString() ??
          data['emailAddress']?.toString() ??
          '';
    } finally {
      if (mounted)
        setState(
          () => coach ? _searchingCoach = false : _searchingAssistant = false,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.club == null ? 'Registrar club' : 'Editar club'),
      ),
      bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: null),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              TextFormField(
                controller: _controller,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre oficial del club',
                  hintText: 'Club Deportivo Caquetá',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Escribe el nombre del club'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico del club',
                ),
                validator: (value) =>
                    value == null ||
                        !RegExp(
                          r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                        ).hasMatch(value.trim())
                    ? 'Escribe un correo válido'
                    : null,
              ),
              const SizedBox(height: 24),
              Text(
                'Representante del club',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _representativeName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del representante',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _representativeDocument,
                decoration: const InputDecoration(
                  labelText: 'Documento del representante',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _representativeEmail,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo del representante',
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Entrenador del club',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _coachDocument,
                decoration: InputDecoration(
                  labelText: 'Documento del entrenador',
                  suffixIcon: IconButton(
                    onPressed: _searchingCoach
                        ? null
                        : () => _lookup(coach: true),
                    icon: _searchingCoach
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _coachName,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Nombre del entrenador',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _coachEmail,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Correo del entrenador',
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Asistente del club',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _assistantDocument,
                decoration: InputDecoration(
                  labelText: 'Documento del asistente',
                  suffixIcon: IconButton(
                    onPressed: _searchingAssistant
                        ? null
                        : () => _lookup(coach: false),
                    icon: _searchingAssistant
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _assistantName,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Nombre del asistente',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _assistantEmail,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Correo del asistente',
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (_formKey.currentState!.validate()) {
                          Navigator.of(context).pop((
                            name: _controller.text.trim(),
                            email: _email.text.trim(),
                            representativeName: _representativeName.text.trim(),
                            representativeDocument: _representativeDocument.text
                                .trim(),
                            representativeEmail: _representativeEmail.text
                                .trim(),
                            coachName: _coachName.text.trim(),
                            coachDocument: _coachDocument.text.trim(),
                            coachEmail: _coachEmail.text.trim(),
                            assistantName: _assistantName.text.trim(),
                            assistantDocument: _assistantDocument.text.trim(),
                            assistantEmail: _assistantEmail.text.trim(),
                          ));
                        }
                      },
                      child: const Text('Guardar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
