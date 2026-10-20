import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/vn_number.dart';

/// Loại ô số.
enum VnNumberKind {
  /// Tiền VND: số nguyên ≥ 0.
  money,

  /// Số lượng / hệ số: có thể có phần lẻ (tối đa [VnNumberField.maxDecimals] số).
  decimal,
}

/// Ô SỐ DÙNG CHUNG (tiền, số lượng, hệ số) – an toàn với bộ gõ tiếng Việt.
///
/// - KHI ĐANG GÕ: ô chỉ chứa đúng những gì người dùng gõ ("35000", "0,5"), app KHÔNG
///   tự sửa chữ (không chèn dấu chấm, không dời con trỏ). Lý do: bộ gõ tiếng Việt
///   (Unikey/EVKey xóa-gõ lại, Telex Windows và bàn phím điện thoại gõ có gạch chân)
///   tự nhớ chữ nó đã gõ; nếu app chèn thêm dấu chấm giữa chừng thì bộ gõ xóa / thay
///   sai chỗ → lặp số (ví dụ "3.500" gõ thêm 0 thành "335.000").
/// - KHI RỜI Ô: mới đổi sang dạng dễ đọc "35.000" / "0,5".
/// - Bên dưới ô luôn có dòng nhỏ "= 35.000 đ" để đọc nhanh khi đang gõ.
///
/// Đọc giá trị khi lưu: [parseVnd] (tiền) hoặc [parseVnNumber] (số lẻ) – nhận cả 2 dạng.
class VnNumberField extends StatefulWidget {
  const VnNumberField({
    super.key,
    required this.controller,
    required this.kind,
    this.labelText,
    this.hintText,
    this.helperText,
    this.prefixText,
    this.unitLabel,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.textInputAction,
    this.autofocus = false,
    this.maxDecimals = 3,
  });

  final TextEditingController controller;
  final VnNumberKind kind;
  final String? labelText;
  final String? hintText;

  /// Ghi chú thêm, hiện dưới dòng "= …".
  final String? helperText;
  final String? prefixText;

  /// Đơn vị hiện cạnh ô và trong dòng "= …" (ví dụ "đ", "g", "ml"). Tiền mặc định "đ".
  final String? unitLabel;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final int maxDecimals;

  @override
  State<VnNumberField> createState() => _VnNumberFieldState();
}

class _VnNumberFieldState extends State<VnNumberField> {
  final _focus = FocusNode();

  bool get _isMoney => widget.kind == VnNumberKind.money;
  String get _unit => widget.unitLabel ?? (_isMoney ? 'đ' : '');

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
    if (widget.autofocus) {
      // Bắt đầu gõ ngay → dùng dạng số thuần từ đầu.
      _setText(_rawText(widget.controller.text));
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  num? _parse(String text) => _isMoney ? parseVnd(text) : parseVnNumber(text);

  /// Dạng số thuần (khi đang gõ). Không đọc được thì giữ nguyên.
  String _rawText(String text) {
    final value = _parse(text);
    if (value == null) return text;
    return _isMoney ? '$value' : formatVnNumberRaw(value, maxDecimals: widget.maxDecimals);
  }

  /// Dạng dễ đọc (khi rời ô). Không đọc được thì giữ nguyên để báo lỗi.
  String _displayText(String text) {
    final value = _parse(text);
    if (value == null) return text;
    return formatVnNumber(value, maxDecimals: _isMoney ? 0 : widget.maxDecimals);
  }

  void _setText(String text) {
    if (text == widget.controller.text) return;
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Vào ô: đổi sang số thuần (lúc này bộ gõ chưa bắt đầu gõ nên an toàn).
  /// Rời ô: đổi sang dạng dễ đọc (bộ gõ đã chốt chữ khi rời ô).
  void _onFocusChanged() {
    _setText(_focus.hasFocus ? _rawText(widget.controller.text) : _displayText(widget.controller.text));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final parsed = _parse(value.text);
        final reading = parsed == null
            ? null
            : '= ${formatVnNumber(parsed, maxDecimals: _isMoney ? 0 : widget.maxDecimals)}'
                '${_unit.isEmpty ? '' : ' $_unit'}';
        final helper = [?reading, ?widget.helperText].join('\n');
        return TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          autofocus: widget.autofocus,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixText: widget.prefixText,
            suffixText: _unit.isEmpty ? null : _unit,
            helperText: helper.isEmpty ? null : helper,
            helperMaxLines: 3,
          ),
          keyboardType: _isMoney
              ? TextInputType.number
              : const TextInputType.numberWithOptions(decimal: true),
          // Chỉ LỌC ký tự không hợp lệ (gõ số bình thường thì chữ không bị đổi).
          inputFormatters: [
            FilteringTextInputFormatter.allow(_isMoney ? RegExp(r'[0-9]') : RegExp(r'[0-9.,]')),
            LengthLimitingTextInputFormatter(_isMoney ? 13 : 16),
          ],
          textInputAction: widget.textInputAction,
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onFieldSubmitted,
          validator: widget.validator,
        );
      },
    );
  }
}
