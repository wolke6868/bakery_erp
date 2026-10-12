import 'package:powersync/powersync.dart';

/// Schema cục bộ cho bản thử. Cột `id` được PowerSync tự thêm.
const spikeSchema = Schema([
  Table('test_notes', [
    Column.text('content'),
    Column.text('created_at'),
    Column.text('owner_id'),
  ]),
]);
