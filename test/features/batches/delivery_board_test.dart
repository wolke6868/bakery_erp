// Test GIỮ LẠI: chế độ giao bánh (bước 3.6d) – tiến độ, tách tab, gom thẻ theo khách, tìm,
// tóm tắt bánh, link bản đồ.
import 'package:bakery_erp/core/calc/order_calc.dart';
import 'package:bakery_erp/core/platform/open_url.dart';
import 'package:bakery_erp/features/batches/models/delivery_board.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:flutter_test/flutter_test.dart';

Order order(
  String id, {
  String customer = 'Lan',
  String? phone,
  DeliveryMethod method = DeliveryMethod.delivery,
  OrderStatus status = OrderStatus.awaitingDelivery,
  int qty = 1,
  int paid = 0,
  DateTime? due,
  String? time,
  String? note,
  String? address,
  List<OrderItemTopping> toppings = const [],
  bool late = false,
}) => Order(
  id: id,
  code: 'DH-$id',
  status: status,
  deliveryMethod: method,
  customerId: 'c-$customer',
  customerName: customer,
  customerPhone: phone,
  deliveryAddress: address,
  dueDate: due,
  dueTime: time,
  note: note,
  paidAmount: paid,
  isLateAddition: late,
  items: [
    OrderItem(
      id: 'i$id',
      productId: 'p1',
      productName: 'Bánh tét',
      unitPrice: 100000,
      quantity: qty,
      toppings: toppings,
    ),
  ],
);

void main() {
  test('tiến độ: chỉ đơn hợp lệ – "Đã giao X/Y đơn · Đã thu A / B đ"', () {
    final p = DeliveryProgress.of([
      order('1', status: OrderStatus.delivered, paid: 100000),
      order('2', qty: 2, paid: 50000),
      order('3', status: OrderStatus.newOrder),
      order('4', status: OrderStatus.cancelled, paid: 70000, qty: 9),
      order('5', status: OrderStatus.onHold, qty: 9),
    ]);
    expect((p.delivered, p.orders, p.paid, p.total), (1, 3, 150000, 400000));
    expect(p.ratio, closeTo(1 / 3, 1e-9));
    expect(DeliveryProgress.of(const []).ratio, 0);
  });

  test('tách 2 tab; gom thẻ theo khách + hình thức; Treo / Hủy không thành thẻ', () {
    final board = buildDeliveryBoard([
      order('1', customer: 'Lan'),
      order('2', customer: 'Lan'), // cùng khách, cùng hình thức → cùng thẻ
      order('3', customer: 'Lan', method: DeliveryMethod.pickup), // khác hình thức → thẻ khác
      order('4', customer: 'Hoa', method: DeliveryMethod.pickup),
      order('5', customer: 'Mai', status: OrderStatus.onHold),
      order('6', customer: 'Mai', status: OrderStatus.cancelled),
    ]);
    expect(board.delivery.count, 1);
    expect(board.delivery.pending.single.orders.map((o) => o.id), ['1', '2']);
    expect(board.pickup.count, 2);
    expect(board.invalid.map((o) => o.id), ['5', '6']);
  });

  test('thẻ đã giao xong xuống phần "Đã giao"; còn 1 đơn chưa giao thì vẫn ở trên', () {
    final board = buildDeliveryBoard([
      order('1', customer: 'Lan', status: OrderStatus.delivered),
      order('2', customer: 'Lan'),
      order('3', customer: 'Hoa', status: OrderStatus.delivered),
    ]);
    expect(board.delivery.pending.map((c) => c.customerName), ['Lan']);
    expect(board.delivery.done.map((c) => c.customerName), ['Hoa']);
    final lan = board.delivery.pending.single;
    expect(lan.awaiting.map((o) => o.id), ['2']);
    expect(lan.deliveredOrders.map((o) => o.id), ['1']);
  });

  test('thẻ cộng dồn tiền; đơn còn nợ; tóm tắt bánh + topping; ghi chú; đơn đặt thêm', () {
    final card = buildDeliveryBoard([
      order(
        '1',
        qty: 10,
        paid: 1000000,
        toppings: [
          const OrderItemTopping(id: 't', toppingId: 'x', toppingName: 'trứng muối', unitPrice: 0, portions: 2),
        ],
        note: 'Gọi trước 30 phút',
        address: '12 Lê Lợi',
      ),
      order('2', qty: 5, paid: 200000, late: true),
    ]).delivery.pending.single;
    expect((card.total, card.paid, card.due), (1500000, 1200000, 300000));
    expect(card.paymentStatus, PaymentStatus.deposit);
    expect(card.ordersOwing.map((o) => o.id), ['2']);
    expect(card.itemsSummary, '10 Bánh tét (+ trứng muối ×2), 5 Bánh tét');
    expect(card.notes, ['Gọi trước 30 phút']);
    expect(card.hasLateAddition, isTrue);
    expect(card.address, '12 Lê Lợi');
  });

  test('sắp thẻ theo ngày giờ hẹn sớm nhất; tìm theo tên không dấu / SĐT', () {
    final orders = [
      order('1', customer: 'Lần', phone: '0912345678', due: DateTime(2026, 11, 5), time: '10:00'),
      order('2', customer: 'Hoa', due: DateTime(2026, 11, 5), time: '08:00'),
      order('3', customer: 'Mai'),
    ];
    expect(buildDeliveryBoard(orders).delivery.pending.map((c) => c.customerName), ['Hoa', 'Lần', 'Mai']);
    expect(buildDeliveryBoard(orders, query: 'lan').delivery.pending.map((c) => c.customerName), ['Lần']);
    expect(buildDeliveryBoard(orders, query: '345 678').delivery.pending.map((c) => c.customerName), ['Lần']);
    // Tiến độ không phụ thuộc ô tìm.
    expect(buildDeliveryBoard(orders, query: 'lan').progress.orders, 3);
  });

  test('link Google Maps mã hoá địa chỉ', () {
    expect(
      googleMapsUrl(' 12 Lê Lợi, Q.1 '),
      'https://www.google.com/maps/search/?api=1&query=12%20L%C3%AA%20L%E1%BB%A3i%2C%20Q.1',
    );
  });
}
