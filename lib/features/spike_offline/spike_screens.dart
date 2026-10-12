import 'dart:async';

import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'spike_db.dart';

/// Chọn màn hình theo trạng thái đăng nhập.
class SpikeGate extends StatelessWidget {
  const SpikeGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) => auth.currentSession == null
          ? const SpikeLoginScreen()
          : const SpikeNotesScreen(),
    );
  }
}

/// Hiện khi chưa dán cấu hình vào app_config.dart.
class SpikeMissingConfigScreen extends StatelessWidget {
  const SpikeMissingConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Chưa có cấu hình.\nHãy dán supabaseUrl, supabasePublishableKey, '
            'powersyncUrl vào lib/core/config/app_config.dart rồi chạy lại.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

class SpikeLoginScreen extends StatefulWidget {
  const SpikeLoginScreen({super.key});

  @override
  State<SpikeLoginScreen> createState() => _SpikeLoginScreenState();
}

class _SpikeLoginScreenState extends State<SpikeLoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Không đăng nhập được: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thử offline – Đăng nhập')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            decoration: const InputDecoration(labelText: 'Mật khẩu'),
            obscureText: true,
            onSubmitted: (_) => _login(),
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          FilledButton(
            onPressed: _busy ? null : _login,
            child: Text(_busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
          ),
        ],
      ),
    );
  }
}

class SpikeNotesScreen extends StatefulWidget {
  const SpikeNotesScreen({super.key});

  @override
  State<SpikeNotesScreen> createState() => _SpikeNotesScreenState();
}

class _SpikeNotesScreenState extends State<SpikeNotesScreen> {
  final _input = TextEditingController();
  static const _uuid = Uuid();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _input.text.trim();
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (text.isEmpty || userId == null) return;
    await spikeDb.execute(
      'INSERT INTO test_notes (id, content, created_at, owner_id) VALUES (?, ?, ?, ?)',
      [_uuid.v4(), text, DateTime.now().toUtc().toIso8601String(), userId],
    );
    _input.clear();
  }

  Future<void> _delete(String id) async {
    await spikeDb.execute('DELETE FROM test_notes WHERE id = ?', [id]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thử offline – Ghi chú'),
        actions: [
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: spikeLogout,
          ),
        ],
      ),
      body: Column(
        children: [
          const SpikeStatusBar(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    decoration: const InputDecoration(hintText: 'Nhập ghi chú…'),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _add, child: const Text('Thêm')),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: spikeDb.watch(
                'SELECT id, content, created_at FROM test_notes ORDER BY created_at DESC',
              ),
              builder: (context, snapshot) {
                final rows = snapshot.data;
                if (rows == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (rows.isEmpty) {
                  return const Center(child: Text('Chưa có ghi chú nào.'));
                }
                return ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    final id = row['id'] as String;
                    return ListTile(
                      title: Text(row['content'] as String? ?? ''),
                      subtitle: Text(_formatTime(row['created_at'] as String?)),
                      trailing: IconButton(
                        tooltip: 'Xóa',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(id),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Thanh trạng thái: kết nối, lần đồng bộ cuối, số thay đổi chờ gửi.
class SpikeStatusBar extends StatefulWidget {
  const SpikeStatusBar({super.key});

  @override
  State<SpikeStatusBar> createState() => _SpikeStatusBarState();
}

class _SpikeStatusBarState extends State<SpikeStatusBar> {
  int _pending = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshPending();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshPending());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshPending() async {
    final stats = await spikeDb.getUploadQueueStats();
    if (mounted && stats.count != _pending) {
      setState(() => _pending = stats.count);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SyncStatus>(
      stream: spikeDb.statusStream,
      initialData: spikeDb.currentStatus,
      builder: (context, snapshot) {
        final status = snapshot.data!;
        final online = status.connected;
        final error = status.anyError;
        return Container(
          width: double.infinity,
          color: online ? Colors.green.shade100 : Colors.red.shade100,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                online
                    ? 'Đang kết nối'
                    : (status.connecting ? 'Mất kết nối (đang thử lại…)' : 'Mất kết nối'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('Đồng bộ lần cuối: ${_formatTime(status.lastSyncedAt?.toIso8601String())}'),
              Text('Thay đổi chờ gửi: $_pending'),
              if (error != null)
                Text(
                  'Lỗi: $error',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.red),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _formatTime(String? iso) {
  final t = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (t == null) return 'chưa có';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)} '
      '${two(t.day)}/${two(t.month)}/${t.year}';
}
