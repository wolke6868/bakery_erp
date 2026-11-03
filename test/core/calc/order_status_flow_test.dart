// Test GIỮ LẠI: bảng chuyển trạng thái đơn (bước 3.6).
import 'package:bakery_erp/core/calc/order_status_flow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nút hợp lệ theo trạng thái', () {
    test('Mới → Chờ giao / Treo / Hủy', () {
      expect(allowedActions(statusNew), [OrderAction.toAwaiting, OrderAction.hold, OrderAction.cancel]);
    });

    test('Chờ giao → Đã giao / Treo / Hủy / Về Mới', () {
      expect(allowedActions(statusAwaiting), [
        OrderAction.deliver,
        OrderAction.hold,
        OrderAction.cancel,
        OrderAction.backToNew,
      ]);
    });

    test('Đã giao → chỉ Hoàn tác (về Chờ giao)', () {
      expect(allowedActions(statusDelivered), [OrderAction.undoDelivery]);
      expect(OrderAction.undoDelivery.target, statusAwaiting);
    });

    test('Treo → Mở lại (về Mới) / Hủy; Đã hủy → Khôi phục (về Mới)', () {
      expect(allowedActions(statusOnHold), [OrderAction.reopen, OrderAction.cancel]);
      expect(allowedActions(statusCancelled), [OrderAction.restore]);
      expect(OrderAction.reopen.target, statusNew);
      expect(OrderAction.restore.target, statusNew);
    });

    test('chặn chuyển không hợp lệ', () {
      expect(canApply(statusNew, OrderAction.deliver), isFalse); // Mới không giao thẳng
      expect(canApply(statusDelivered, OrderAction.cancel), isFalse);
      expect(canApply(statusCancelled, OrderAction.hold), isFalse);
      expect(canApply(statusOnHold, OrderAction.deliver), isFalse);
      expect(canApply('la', OrderAction.restore), isFalse);
      expect(allowedActions('la'), isEmpty);
    });
  });

  group('cột đi kèm', () {
    final now = DateTime.utc(2026, 11, 3, 3, 30);

    test('Đã giao ghi delivered_at (mặc định bây giờ, sửa được); xóa lý do', () {
      final c = applyAction(OrderAction.deliver, now: now, note: 'bỏ qua');
      expect((c.status, c.deliveredAt, c.statusNote), (statusDelivered, now, null));
      final edited = applyAction(OrderAction.deliver, now: now, deliveredAtUtc: DateTime.utc(2026, 11, 2, 23));
      expect(edited.deliveredAt, DateTime.utc(2026, 11, 2, 23));
    });

    test('Hoàn tác giao xóa delivered_at', () {
      final c = applyAction(OrderAction.undoDelivery, now: now);
      expect((c.status, c.deliveredAt), (statusAwaiting, null));
    });

    test('Treo / Hủy lưu lý do (không bắt buộc, bỏ khoảng trắng)', () {
      expect(applyAction(OrderAction.hold, now: now, note: '  khách hẹn lại  ').statusNote, 'khách hẹn lại');
      expect(applyAction(OrderAction.cancel, now: now, note: '   ').statusNote, isNull);
      expect(applyAction(OrderAction.cancel, now: now).statusNote, isNull);
    });

    test('Mở lại / Khôi phục / Về Mới / Chờ giao xóa lý do', () {
      for (final a in [OrderAction.reopen, OrderAction.restore, OrderAction.backToNew, OrderAction.toAwaiting]) {
        final c = applyAction(a, now: now, note: 'lý do cũ');
        expect(c.statusNote, isNull, reason: a.name);
        expect(c.deliveredAt, isNull, reason: a.name);
      }
    });
  });
}
