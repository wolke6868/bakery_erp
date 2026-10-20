import 'package:flutter/material.dart';

/// Khung màn Thêm / Sửa: tiêu đề + nội dung cuộn được + nút Lưu to ở dưới cùng.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.formKey,
    required this.onSave,
    required this.children,
    this.saving = false,
    this.saveLabel = 'Lưu',
  });

  final String title;
  final GlobalKey<FormState> formKey;
  final VoidCallback onSave;
  final List<Widget> children;
  final bool saving;
  final String saveLabel;

  Future<void> _commitTypingThenSave() async {
    await commitTyping();
    onSave();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: saving ? null : _commitTypingThenSave,
              icon: const Icon(Icons.check),
              label: Text(saving ? 'Đang lưu…' : saveLabel),
            ),
          ),
        ),
      ),
    );
  }
}

/// Khoảng cách chuẩn giữa các ô trong form.
const formGap = SizedBox(height: 16);

/// Gọi TRƯỚC khi đọc chữ trong ô để lưu (dùng cho mọi nút Lưu, kể cả trong hộp thoại).
/// Bộ gõ tiếng Việt kiểu gạch chân (Telex của Windows, bàn phím điện thoại) có thể
/// còn chữ đang gõ dở: bỏ chọn ô để trình duyệt chốt chữ, đợi 1 khung hình.
Future<void> commitTyping() async {
  FocusManager.instance.primaryFocus?.unfocus();
  await WidgetsBinding.instance.endOfFrame;
}
