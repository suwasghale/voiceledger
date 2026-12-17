import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/shared_split.dart';
import '../../providers/sync_provider.dart';
import '../../services/api_client.dart';
import '../../services/sync_service.dart';
import '../../services/sync_session.dart';
import '../../utils/money_format.dart';

/// Account & sync (route `/sync`): log in or register with our Django
/// API, sync now, and see what other users shared with me.
///
/// The app works fully offline; this screen is the only place that needs
/// the server.
class SyncScreen extends StatelessWidget {
  /// Creates the screen.
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SyncProvider sync = context.watch<SyncProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Account & sync')),
      body: Center(
        child: ConstrainedBox(
          // Comfortable width on tablets.
          constraints: const BoxConstraints(maxWidth: 640),
          child: sync.isLoggedIn ? const _Account() : const AccountForm(),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- logged in ---

class _Account extends StatelessWidget {
  const _Account();

  @override
  Widget build(BuildContext context) {
    final SyncProvider sync = context.watch<SyncProvider>();
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final DateTime? last = sync.lastSync;
    final String? error = sync.lastError;
    final SyncReport? report = sync.lastReport;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: ListTile(
            leading: CircleAvatar(
              child: Text(sync.username!.substring(0, 1).toUpperCase()),
            ),
            title: Text(sync.username!),
            subtitle: Text(sync.baseUrl),
            trailing: TextButton(
              onPressed: sync.busy
                  ? null
                  : () => unawaited(_confirmLogout(context)),
              child: const Text('Log out'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Sync', style: text.titleMedium),
                const SizedBox(height: 8),
                Text(
                  last == null
                      ? 'Not synced yet'
                      : 'Last synced ${DateFormat('d MMM, h:mm a').format(last.toLocal())}',
                ),
                Text(
                  sync.pending == 0
                      ? 'Everything is uploaded'
                      : '${sync.pending} change${sync.pending == 1 ? '' : 's'} waiting to upload',
                ),
                if (report != null)
                  Text(
                    'Last run: sent ${report.sent}, received ${report.received}, '
                    'shared with you ${report.shared}'
                    '${report.failed > 0 ? ', ${report.failed} refused' : ''}',
                    style: text.bodySmall,
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(Icons.cloud_off, color: colors.error, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            error,
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: sync.busy ? null : () => unawaited(sync.syncNow()),
                  icon: sync.busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: Text(sync.busy ? 'Syncing…' : 'Sync now'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Shared with you', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Expenses other VoiceLedger users split with you. They also '
          'appear in History and People after a sync.',
          style: text.bodySmall,
        ),
        // Reloads after every sync (the key changes).
        SharedWithMeList(key: ValueKey<DateTime?>(last)),
        TextButton(
          onPressed: sync.busy ? null : () => _delete(context),
          child: const Text('Delete cloud account'),
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context) async {
    final sync = context.read<SyncProvider>();
    String password = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete cloud account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Permanently delete your server account, contacts and expenses. This phone keeps its local ledger.',
              ),
              TextField(
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current password',
                ),
                onChanged: (v) => password = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await sync.deleteAccount(password);
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final SyncProvider sync = context.read<SyncProvider>();
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'Your expenses stay on this phone. Changes made while logged out '
          'are uploaded when you log in again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (sure == true) await sync.logout();
  }
}

/// The live "shared with me" list straight from `GET /api/splits`.
///
/// A [FutureBuilder] rebuilds for each state of the request: *waiting*
/// (spinner), *error* (message + Retry) and *data* (the list).
class SharedWithMeList extends StatefulWidget {
  /// Creates the list.
  const SharedWithMeList({super.key});

  @override
  State<SharedWithMeList> createState() => _SharedWithMeListState();
}

class _SharedWithMeListState extends State<SharedWithMeList> {
  // The Future is created once (not in build), or every rebuild would
  // start a new request.
  late Future<List<SharedSplit>> _future = _load();

  Future<List<SharedSplit>> _load() =>
      context.read<SyncProvider>().fetchShared();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SharedSplit>>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<List<SharedSplit>> snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(semanticsLabel: 'Loading'),
            ),
          );
        }
        if (snap.hasError) {
          final Object? error = snap.error;
          return ListTile(
            leading: const Icon(Icons.cloud_off),
            title: Text(
              error is ApiException ? error.message : 'Could not load.',
            ),
            trailing: TextButton(
              // A block body, not `=>`: setState must not return the
              // new Future (Flutter refuses async setState callbacks).
              onPressed: () => setState(() {
                _future = _load();
              }),
              child: const Text('Retry'),
            ),
          );
        }
        final List<SharedSplit> items = snap.data!;
        if (items.isEmpty) {
          return const ListTile(
            leading: Icon(Icons.inbox_outlined),
            title: Text('Nothing shared with you yet'),
            subtitle: Text(
              'When a friend adds you (by your e-mail or phone) to a split, '
              'it shows up here.',
            ),
          );
        }
        return Column(
          children: <Widget>[
            for (final SharedSplit s in items)
              ListTile(
                leading: CircleAvatar(
                  child: Text(s.owner.substring(0, 1).toUpperCase()),
                ),
                title: Text(s.description.isEmpty ? s.category : s.description),
                subtitle: Text(
                  '${s.owner} paid ${MoneyFormat.format(s.total)} · '
                  '${DateFormat('d MMM').format(s.dateTime)}',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      MoneyFormat.format(s.share),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      s.settled ? 'paid back' : 'you owe',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------- logged out ---

/// Log in / register form.
class AccountForm extends StatefulWidget {
  /// Creates the form.
  const AccountForm({super.key});

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _server = TextEditingController(
    text: context.read<SyncProvider>().baseUrl,
  );
  final TextEditingController _login = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _register = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _server,
      _login,
      _email,
      _phone,
      _password,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _required(String? v) =>
      (v ?? '').trim().isEmpty ? 'Required' : null;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final SyncProvider sync = context.read<SyncProvider>();
    setState(() => _error = null);
    try {
      if (SyncSession.editable) await sync.setBaseUrl(_server.text);
      if (_register) {
        await sync.register(
          username: _login.text.trim(),
          email: _email.text.trim(),
          password: _password.text,
          phone: _phone.text.trim(),
        );
      } else {
        await sync.login(login: _login.text.trim(), password: _password.text);
      }
    } on ApiException catch (e) {
      // Shows e.g. "username: This username is taken." under the form.
      if (mounted) setState(() => _error = e.message);
    } on PlatformException {
      if (mounted) {
        setState(
          () =>
              _error = 'Could not secure this login on your device. Try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool busy = context.watch<SyncProvider>().busy;
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const Icon(Icons.cloud_sync_outlined, size: 56),
          const SizedBox(height: 8),
          Text(
            'Back up your expenses and share splits with friends. '
            'Optional. First login links this ledger to one account. Speech may require internet.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('Log in')),
              ButtonSegment<bool>(value: true, label: Text('Register')),
            ],
            selected: <bool>{_register},
            onSelectionChanged: (Set<bool> s) => setState(() {
              _register = s.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 16),
          if (SyncSession.editable)
            TextFormField(
              controller: _server,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Server address',
                helperText: 'Emulator: http://10.0.2.2:8000 · Phone: http://<laptop IP>:8000',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
              validator: (String? v) {
                final String url = ApiClient.normaliseBaseUrl(v ?? '');
                final Uri? uri = Uri.tryParse(url);
                return uri == null || uri.host.isEmpty
                    ? 'Enter an address like http://10.0.2.2:8000'
                    : null;
              },
            ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _login,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: _register ? 'Username' : 'Username or e-mail',
              prefixIcon: const Icon(Icons.person_outline),
            ),
            validator: (String? v) => _register && (v ?? '').trim().length < 3
                ? 'At least 3 characters'
                : _required(v),
          ),
          if (_register) ...<Widget>[
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'E-mail',
                helperText: 'Friends add you to splits with this',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              validator: (String? v) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                      .hasMatch((v ?? '').trim())
                  ? null
                  : 'Enter a valid e-mail',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _password,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => unawaited(_submit()),
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
            validator: (String? v) => _register && (v ?? '').length < 8
                ? 'At least 8 characters'
                : _required(v),
          ),
          if (_error case final String error)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error, style: TextStyle(color: colors.error)),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy ? null : () => unawaited(_submit()),
            child: busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_register ? 'Create account' : 'Log in'),
          ),
        ],
      ),
    );
  }
}
