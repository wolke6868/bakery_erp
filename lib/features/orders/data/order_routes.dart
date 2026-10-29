/// Đường dẫn CHUNG mở form đơn: tạo mới `/orders/new` hoặc sửa `/orders/<id>/edit`,
/// kèm `?batch=<id>` để chọn sẵn đợt (dùng được từ bất kỳ chỗ nào: chi tiết đợt, Gom đơn…).
/// Form mở bằng `?batch=` lưu xong trả về id đơn và quay về màn đã mở.
String orderFormLocation({String? orderId, String? batchId}) {
  final path = orderId == null ? '/orders/new' : '/orders/$orderId/edit';
  return batchId == null ? path : Uri(path: path, queryParameters: {'batch': batchId}).toString();
}
