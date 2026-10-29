/// Ngoài web (test): lưu trong bộ nhớ.
final _memory = <String, String>{};

String? readLocalPrefNative(String key) => _memory[key];

void writeLocalPrefNative(String key, String value) => _memory[key] = value;
