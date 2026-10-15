import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/store_repository.dart';
import '../data/store_session.dart';
import '../widgets/store_code_card.dart';
import '../widgets/store_scaffold.dart';

/// Tạo cửa hàng mới (CẦN MẠNG). Gọi xong chờ dữ liệu đồng bộ về máy,
/// rồi hiện mã cửa hàng để gửi cho nhân viên.
class CreateStoreScreen extends StatefulWidget {
  const CreateStoreScreen({super.key, required this.session});

  final StoreSession session;

  @override
  State<CreateStoreScreen> createState() => _CreateStoreScreenState();
}

class _CreateStoreScreenState extends State<CreateStoreScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;
  CreatedStore? _created;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final store = await const StoreRepository().createStore(_name.text);
      await widget.session.selectStore(store.id);
      if (mounted) setState(() => _created = store);
    } on StoreFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return Scaffold(
      appBar: AppBar(title: const Text('Tạo cửa hàng mới')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: created == null ? _buildForm() : _buildSuccess(created),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _name,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Tên cửa hàng',
              hintText: 'Ví dụ: Tiệm bánh Hoa Mai',
            ),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên cửa hàng' : null,
          ),
        ),
        const SizedBox(height: 8),
        const Text('Cần kết nối mạng để tạo cửa hàng.'),
        const SizedBox(height: 24),
        if (_error != null) ErrorBox(_error!),
        if (_busy)
          const Column(
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Đang tạo cửa hàng và đồng bộ về máy…'),
            ],
          )
        else
          WideButton(icon: Icons.add_business, label: 'Tạo cửa hàng', onPressed: _submit),
      ],
    );
  }

  Widget _buildSuccess(CreatedStore store) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(Icons.check_circle, size: 64, color: Colors.green.shade700),
        const SizedBox(height: 12),
        Text(
          'Đã tạo cửa hàng "${store.name}"',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        StoreCodeCard(storeName: store.name, code: store.code),
        const SizedBox(height: 24),
        WideButton(
          icon: Icons.arrow_forward,
          label: 'Vào cửa hàng',
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }
}
