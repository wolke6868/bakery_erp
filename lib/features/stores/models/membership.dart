/// Một dòng store_members của người đang đăng nhập.
class Membership {
  const Membership({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.storeCode,
    required this.role,
    required this.status,
  });

  factory Membership.fromRow(Map<String, dynamic> row) => Membership(
        id: row['id'] as String,
        storeId: row['store_id'] as String,
        // Tên hiện tại của cửa hàng (chỉ có khi đã duyệt), nếu không thì tên lưu sẵn.
        storeName: (row['current_store_name'] as String?) ?? (row['store_name'] as String? ?? ''),
        storeCode: row['store_code'] as String?,
        role: row['role'] as String? ?? 'staff',
        status: row['status'] as String? ?? 'pending',
      );

  final String id;
  final String storeId;
  final String storeName;
  final String? storeCode;
  final String role;

  /// pending | approved | rejected | removed
  final String status;

  bool get isApproved => status == 'approved';
  bool get isPending => status == 'pending';
  bool get isOwner => role == 'owner';
}
