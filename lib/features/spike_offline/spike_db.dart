import 'package:powersync/powersync.dart';

import '../../core/data/app_database.dart';

/// Bản thử dùng chung database của app (lib/core/data). Bảng test_notes
/// nằm trong appSchema cho tới khi xóa bản thử ở bước 1.7.
PowerSyncDatabase get spikeDb => appDb;
