part of '../../app.dart';

class LeaderProfile {
  final String uid;
  final String name;
  final String email;
  final String role;
  final String zone;
  final String status;

  const LeaderProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.zone,
    required this.status,
  });

  factory LeaderProfile.fromDoc(String uid, Map<String, dynamic> data) {
    return LeaderProfile(
      uid: uid,
      name: safeString(data, 'name', 'Usuario'),
      email: safeString(data, 'email'),
      role: safeString(data, 'role', 'leader'),
      zone: _normalizeLeaderZone(safeString(data, 'zone')),
      status: safeString(data, 'status', 'inactivo'),
    );
  }
}

class AuthGate extends StatelessWidget {
  final String section;
  final String? activityId, jovenId, selectedLeaderId, selectedZone;
  const AuthGate({
    super.key,
    this.section = 'dashboard',
    this.activityId,
    this.jovenId,
    this.selectedLeaderId,
    this.selectedZone,
  });
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: auth.authStateChanges(),
    builder: (context, session) {
      if (session.hasError) {
        return const Scaffold(
          body: _ErrorState('No se pudo comprobar la sesión.'),
        );
      }
      if (session.connectionState == ConnectionState.waiting) {
        return const SplashLoading();
      }
      final user = session.data;
      if (user == null) return const LoginPage();
      return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        key: ValueKey(user.uid),
        stream: db.collection('leaders').doc(user.uid).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Scaffold(
              body: _ErrorState(
                _errorMessage(snap.error!),
                onRetry: () => auth.signOut(),
              ),
            );
          }
          if (!snap.hasData) return const SplashLoading();
          final data = snap.data!.data();
          if (data == null) {
            return const AccessDeniedPage(
              message:
                  'Tu cuenta todavía no tiene un perfil. Contacta al administrador.',
            );
          }
          final leader = LeaderProfile.fromDoc(user.uid, data);
          if (leader.status != 'activo' ||
              !['admin', 'leader'].contains(leader.role)) {
            return const AccessDeniedPage(
              message: 'Tu cuenta está inactiva. Contacta al administrador.',
            );
          }
          if (activityId != null) {
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: db.collection('actividades').doc(activityId).snapshots(),
              builder: (context, activity) {
                if (activity.hasError) {
                  return Scaffold(
                    body: _ErrorState(_errorMessage(activity.error!)),
                  );
                }
                if (!activity.hasData) return const SplashLoading();
                final activityData = activity.data!.data();
                if (activityData == null) {
                  return const Scaffold(
                    body: _ErrorState('Actividad no encontrada.'),
                  );
                }
                return AsistenciaPage(
                  key: ValueKey(
                    '$activityId:${user.uid}:${leader.role}:$selectedLeaderId:$selectedZone',
                  ),
                  activityId: activityId!,
                  activityData: activityData,
                  currentUser: user,
                  leader: leader,
                  selectedLeaderId: isAdmin(leader.role)
                      ? selectedLeaderId
                      : null,
                  selectedZone: isAdmin(leader.role) ? selectedZone : null,
                );
              },
            );
          }
          if (jovenId != null) {
            return HistorialJovenPage(
              jovenId: jovenId!,
              currentUser: user,
              leader: leader,
            );
          }
          return HomeShell(
            key: ValueKey('${user.uid}:${leader.role}'),
            currentUser: user,
            leader: leader,
            section: section,
          );
        },
      );
    },
  );
}

class SplashLoading extends StatelessWidget {
  const SplashLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('Abriendo JV Líderes…'),
          ],
        ),
      ),
    );
  }
}

class AccessDeniedPage extends StatelessWidget {
  final String message;
  const AccessDeniedPage({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 34,
                    child: Icon(Icons.lock_outline, size: 34),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Acceso restringido',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => auth.signOut(),
                    icon: const Icon(Icons.logout),
                    label: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LoginPage extends StatefulWidget {
  final Future<void> Function(String email, String password)? signIn;
  final Future<void> Function(String email)? resetPassword;
  const LoginPage({super.key, this.signIn, this.resetPassword});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const String _backgroundAsset = 'assets/images/login_background.jpeg';

  final formKey = GlobalKey<FormState>();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool loading = false;
  bool obscure = true;
  String? error;

  Future<void> _login() async {
    if (loading || !(formKey.currentState?.validate() ?? false)) return;

    setState(() {
      loading = true;
      error = null;
    });

    try {
      if (widget.signIn != null) {
        await widget.signIn!(emailCtrl.text.trim(), passCtrl.text);
      } else {
        await auth.signInWithEmailAndPassword(
          email: emailCtrl.text.trim(),
          password: passCtrl.text,
        );
      }
      TextInput.finishAutofillContext();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => error = _errorMessage(e));
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Ocurrió un error inesperado. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _resetPassword() async {
    if (loading) return;
    final resetKey = GlobalKey<FormState>();
    var address = emailCtrl.text.trim();
    final email = await showDialog<String>(
      context: context,
      builder: (context) {
        void submit() {
          if (resetKey.currentState?.validate() ?? false) {
            Navigator.of(context).pop(address);
          }
        }

        return AlertDialog(
          title: const Text('Recuperar contraseña'),
          scrollable: true,
          content: Form(
            key: resetKey,
            child: TextFormField(
              initialValue: address,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Correo de tu cuenta',
              ),
              onChanged: (value) => address = value.trim(),
              validator: (_) => validateEmail(address),
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: submit,
              child: const Text('Enviar instrucciones'),
            ),
          ],
        );
      },
    );
    if (!mounted || email == null || loading) return;
    emailCtrl.text = email;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (widget.resetPassword != null) {
        await widget.resetPassword!(email);
      } else {
        await auth.sendPasswordResetEmail(email: email);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Si el correo tiene una cuenta, recibirás instrucciones para recuperar el acceso.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = _errorMessage(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    emailCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 860;
            final inset = wide ? 32.0 : 20.0;
            return SingleChildScrollView(
              padding: EdgeInsets.all(inset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (box.maxHeight - 2 * inset)
                      .clamp(0, double.infinity)
                      .toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1100 : 460),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: wide
                          ? Row(
                              children: [
                                Expanded(
                                  child: _loginCard(context, wide: true),
                                ),
                                Expanded(
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    child: Image.asset(
                                      _backgroundAsset,
                                      fit: BoxFit.cover,
                                      semanticLabel: 'Foto del grupo juvenil',
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : _loginCard(context, wide: false),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _loginCard(BuildContext context, {required bool wide}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.all(wide ? 40 : 22),
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                children: [
                  _SectionIcon(Icons.groups_rounded),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'JV Líderes',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: JVTheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: wide ? 30 : 20),
              Semantics(
                header: true,
                child: Text(
                  'Inicia sesión',
                  style: TextStyle(
                    color: JVTheme.ink,
                    fontSize: wide ? 36 : 29,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                    letterSpacing: -.6,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                'Usa el correo de tu cuenta de líder para consultar tus jóvenes, actividades y asistencias.',
                style: TextStyle(color: JVTheme.muted, height: 1.4),
              ),
              const SizedBox(height: 22),
              TextFormField(
                controller: emailCtrl,
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (value) {
                  final email = (value ?? '').trim();
                  if (email.isEmpty) return 'Ingresa tu correo.';
                  return validateEmail(email) == null
                      ? null
                      : 'Ingresa un correo válido.';
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: passCtrl,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _login(),
                textInputAction: TextInputAction.done,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: obscure
                        ? 'Mostrar contraseña'
                        : 'Ocultar contraseña',
                    onPressed: () => setState(() => obscure = !obscure),
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Ingresa tu contraseña.';
                  }
                  if (value.length < 6) {
                    return 'Debe tener al menos 6 caracteres.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: loading ? null : _resetPassword,
                  child: const Text('Olvidé mi contraseña'),
                ),
              ),
              if (error != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      error!,
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 5),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: loading ? null : _login,
                  icon: loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward_rounded),
                  label: Text(loading ? 'Procesando…' : 'Entrar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
