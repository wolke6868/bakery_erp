// Đổi lỗi server từ chối (bảng sync_rejections) thành câu tiếng Việt dễ hiểu.

const _tableNames = {
  'profiles': 'hồ sơ',
  'stores': 'cửa hàng',
  'store_members': 'thành viên',
  'customers': 'khách hàng',
  'ingredients': 'nguyên liệu',
  'semi_components': 'công thức bán thành phẩm',
  'products': 'bánh',
  'product_ingredients': 'công thức bánh',
  'toppings': 'topping',
  'topping_ingredients': 'công thức topping',
  'batches': 'đợt bánh',
  'orders': 'đơn hàng',
  'order_items': 'dòng bánh trong đơn',
  'order_item_toppings': 'topping trong đơn',
  'payments': 'lần thanh toán',
  'cooking_rounds': 'lượt nấu',
  'cooking_round_items': 'bánh trong lượt nấu',
  'purchases': 'phiếu đi chợ',
  'purchase_items': 'dòng phiếu đi chợ',
  'purchase_batches': 'liên kết phiếu đi chợ – đợt',
  'batch_expenses': 'chi phí khác',
};

/// Danh mục: xóa khi đang được dùng thì nên "Ngừng dùng".
const _catalogTables = {'customers', 'ingredients', 'products', 'toppings'};

String tableLabel(String table) => _tableNames[table] ?? table;

/// Ví dụ: "Thêm khách hàng", "Sửa đơn hàng", "Xóa bánh".
String rejectionTitle(String table, String op) {
  final action = switch (op) {
    'PUT' => 'Thêm',
    'PATCH' => 'Sửa',
    'DELETE' => 'Xóa',
    _ => 'Thay đổi',
  };
  return '$action ${tableLabel(table)}';
}

/// Giải thích vì sao server từ chối. [data] = dữ liệu đã gửi (để nêu tên cụ thể).
String explainRejection({
  required String table,
  required String op,
  required String code,
  required String message,
  Map<String, dynamic>? data,
}) {
  final what = tableLabel(table);
  // Trùng tên danh mục (unique index ở migration 0004).
  if (code == '23505' && _catalogTables.contains(table)) {
    final name = data?['name'] as String?;
    final named = name == null || name.isEmpty ? '' : ' "$name"';
    return 'Tên $what$named đã có người khác thêm trước – hãy đổi tên khác.';
  }
  switch (code) {
    // Lỗi riêng do trigger báo (migration 0005 – bán thành phẩm).
    case 'BK001':
      return 'Chỉ bán thành phẩm mới có công thức theo mẻ. Có thể nguyên liệu này vừa '
          'bị đổi loại ở máy khác.';
    case 'BK002':
      return 'Thành phần của bán thành phẩm chỉ được là Nguyên liệu hoặc Vật tư, không được '
          'là bán thành phẩm khác.';
    case 'BK003':
      return 'Bán thành phẩm không mua ngoài chợ nên không đưa vào phiếu đi chợ được. '
          'Hãy mua các nguyên liệu làm ra nó.';
    case 'BK004':
      return 'Không đổi loại nguyên liệu được vì đang được dùng: $message';
    case '23503':
      if (op == 'DELETE') {
        final hint = _catalogTables.contains(table)
            ? ' Hãy chọn "Ngừng dùng" thay vì xóa.'
            : '';
        return 'Không xóa được $what vì đang được dùng ở nơi khác '
            '(ví dụ trong đơn hàng, công thức hoặc phiếu đi chợ).$hint';
      }
      return 'Không lưu được $what vì liên kết tới dữ liệu không còn tồn tại '
          'hoặc thuộc cửa hàng khác.';
    case '42501':
      return 'Bạn không có quyền thay đổi $what này. Có thể bạn không còn là thành viên '
          'của cửa hàng, hoặc dữ liệu thuộc cửa hàng khác.';
    case '23505':
      return 'Không lưu được vì trùng với dữ liệu đã có '
          '(ví dụ nguyên liệu đã có sẵn trong công thức).';
    case '23514' when table == 'ingredients':
      return 'Không lưu được nguyên liệu: bán thành phẩm phải có "1 mẻ ra bao nhiêu", còn '
          'nguyên liệu / vật tư phải có đơn vị mua và hệ số quy đổi.';
    case '23514' when table == 'semi_components':
      return 'Không lưu được công thức bán thành phẩm: số lượng phải lớn hơn 0 và bán '
          'thành phẩm không được tự chứa chính nó.';
    case '23514':
      return 'Không lưu được $what vì có giá trị không hợp lệ '
          '(ví dụ số lượng phải lớn hơn 0, hoặc đổi trạng thái không đúng thứ tự).';
    case '23502':
      return 'Không lưu được $what vì thiếu thông tin bắt buộc.';
    case 'NO_ROWS':
      return 'Không sửa được $what vì nó đã bị xóa ở máy khác, '
          'hoặc bạn không còn quyền sửa.';
    case 'P0001':
      return 'Server từ chối: $message';
  }
  if (code.startsWith('22')) {
    return 'Không lưu được $what vì dữ liệu sai định dạng.';
  }
  return 'Server từ chối thay đổi này.';
}
