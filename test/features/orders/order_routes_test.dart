// Test GIỮ LẠI: đường dẫn chung mở form đơn (chọn sẵn đợt bằng ?batch=).
import 'package:bakery_erp/features/orders/data/order_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tạo mới / sửa, có hoặc không chọn sẵn đợt', () {
    expect(orderFormLocation(), '/orders/new');
    expect(orderFormLocation(batchId: 'b1'), '/orders/new?batch=b1');
    expect(orderFormLocation(orderId: 'o1'), '/orders/o1/edit');
    expect(orderFormLocation(orderId: 'o1', batchId: 'b1'), '/orders/o1/edit?batch=b1');
    expect(Uri.parse(orderFormLocation(batchId: 'a b&c')).queryParameters['batch'], 'a b&c');
  });
}
