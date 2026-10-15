import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../data/store_repository.dart';
import '../widgets/store_scaffold.dart';

/// Nhập mã cửa hàng để xin tham gia (CẦN MẠNG).
class JoinStoreScreen extends StatefulWidget {
  const JoinStoreScreen({super.key});

  @override
  State<JoinStoreScreen> createState() => _JoinStoreScreenState();
}

class _JoinStoreScreenState extends State<JoinStoreScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await const StoreRepository().requestJoin(_code.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã gửi yêu cầu tham gia "${result.storeName}". Chờ chủ quán duyệt.')),
      );
      context.go('/');
    } on StoreFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tham gia cửa hàng')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Nhập mã cửa hàng (6 ký tự) do chủ quán gửi cho bạn.'),
                  const SizedBox(height: 16),
                  Form(
                    key: _formKey,
                    child: TextFormField(
                      controller: _code,
                      enabled: !_busy,
                      decoration: const InputDecoration(labelText: 'Mã cửa hàng'),
                      style: const TextStyle(fontSize: 24, letterSpacing: 6, fontWeight: FontWeight.w700),
                      textAlign: TextAlign.center,
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      inputFormatters: [
                        FilteringTextInputFormatter.deny(RegExp(r'\s')),
                        _UpperCaseFormatter(),
                        LengthLimitingTextInputFormatter(6),
                      ],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      validator: (v) => RegExp(r'^[A-Z0-9]{6}$').hasMatch(v ?? '')
                          ? null
                          : 'Mã cửa hàng gồm 6 chữ cái hoặc số',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('Cần kết nối mạng để tham gia cửa hàng.'),
                  const SizedBox(height: 24),
                  if (_error != null) ErrorBox(_error!),
                  if (_busy)
                    const Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Đang gửi yêu cầu…'),
                      ],
                    )
                  else
                    WideButton(icon: Icons.send, label: 'Gửi yêu cầu tham gia', onPressed: _submit),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tự viết hoa khi gõ.
class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}
