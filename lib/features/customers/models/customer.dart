/// Khách hàng (bảng customers).
class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone,
    this.address,
    this.note,
    this.isActive = true,
  });

  factory Customer.fromRow(Map<String, dynamic> row) => Customer(
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        phone: row['phone'] as String?,
        address: row['address'] as String?,
        note: row['note'] as String?,
        isActive: (row['is_active'] as int? ?? 1) != 0,
      );

  final String id;
  final String name;
  final String? phone;
  final String? address;
  final String? note;
  final bool isActive;

  bool get hasPhone => phone != null && phone!.isNotEmpty;
}
