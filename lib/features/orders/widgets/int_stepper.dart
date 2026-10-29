import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Ô số nguyên có nút − / + (số lượng bánh, số phần topping). Gõ được trực tiếp:
/// ô chỉ LỌC chữ số, không tự sửa chữ khi đang gõ (an toàn với bộ gõ tiếng Việt).
class IntStepper extends StatefulWidget {
  const IntStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 9999,
    this.suffix,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  /// Chữ sau số, ví dụ "cái", "phần".
  final String? suffix;

  @override
  State<IntStepper> createState() => _IntStepperState();
}

class _IntStepperState extends State<IntStepper> {
  late final _controller = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Rời ô mà để trống / quá giới hạn → trả về số hợp lệ.
    _focus.addListener(() {
      if (!_focus.hasFocus) _controller.text = '${widget.value}';
    });
  }

  @override
  void didUpdateWidget(IntStepper old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != '${widget.value}') {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _set(int v) {
    final clamped = v.clamp(widget.min, widget.max);
    _controller.text = '$clamped';
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          tooltip: 'Bớt 1',
          onPressed: widget.value > widget.min ? () => _set(widget.value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 76,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            decoration: InputDecoration(
              isDense: true,
              suffixText: widget.suffix,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            ),
            onChanged: (text) {
              final v = int.tryParse(text);
              if (v != null && v >= widget.min && v <= widget.max) widget.onChanged(v);
            },
          ),
        ),
        IconButton.outlined(
          tooltip: 'Thêm 1',
          onPressed: widget.value < widget.max ? () => _set(widget.value + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
