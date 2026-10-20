// Xử lý chữ tiếng Việt: bỏ dấu để tìm kiếm, so sánh để sắp xếp theo bảng chữ cái tiếng Việt.

/// Mỗi nhóm: nguyên âm gốc + 5 dấu thanh theo thứ tự từ điển:
/// không dấu, huyền, hỏi, ngã, sắc, nặng.
const _toneGroups = [
  'aàảãáạ', 'ăằẳẵắặ', 'âầẩẫấậ',
  'eèẻẽéẹ', 'êềểễếệ',
  'iìỉĩíị',
  'oòỏõóọ', 'ôồổỗốộ', 'ơờởỡớợ',
  'uùủũúụ', 'ưừửữứự',
  'yỳỷỹýỵ',
];

/// Thứ tự bảng chữ cái tiếng Việt (thêm f, j, w, z cho tên nước ngoài).
const _alphabet = 'aăâbcdđeêfghijklmnoôơpqrstuưvwxyz';

/// Chữ có dấu → (chữ cái không dấu thanh, dấu thanh 0..5). Ví dụ 'ặ' → ('ă', 5).
final Map<String, (String, int)> _toneOf = {
  for (final group in _toneGroups)
    for (var tone = 0; tone < group.length; tone++) group[tone]: (group[0], tone),
};

/// Chữ cái → chữ Latin không dấu dùng khi tìm kiếm.
const _plain = {'ă': 'a', 'â': 'a', 'đ': 'd', 'ê': 'e', 'ô': 'o', 'ơ': 'o', 'ư': 'u'};

/// Dấu kết hợp (khi chữ được gõ tách dấu, ví dụ "a" + "̀").
final _combiningMarks = RegExp('[̀-ͯ]');

/// Chữ thường, bỏ hết dấu, gộp khoảng trắng. "Nguyễn Thị Thảo" → "nguyen thi thao".
String foldVietnamese(String text) {
  final lower = text.toLowerCase().replaceAll(_combiningMarks, '');
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    final base = _toneOf[char]?.$1 ?? char;
    buffer.write(_plain[base] ?? base);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Khóa so trùng tên danh mục: bỏ khoảng trắng đầu/cuối, gộp nhiều khoảng trắng,
/// chữ thường; GIỮ dấu ("An" khác "Ân"). Khớp với unique index ở migration 0004.
/// "  Chị   LAN " → "chị lan".
String nameKey(String name) => cleanName(name).toLowerCase();

/// Tên gọn trước khi lưu: bỏ khoảng trắng đầu/cuối, gộp nhiều khoảng trắng. Giữ hoa thường.
String cleanName(String name) => name.replaceAll(RegExp(r'\s+'), ' ').trim();

/// So sánh theo bảng chữ cái tiếng Việt: "An" < "Ăn" < "Bình" < "Đào" < "Ê"...
/// Trước hết so chữ cái, giống nhau thì so dấu thanh (a < à < ả < ã < á < ạ).
int compareVietnamese(String a, String b) {
  final ka = _sortKey(a);
  final kb = _sortKey(b);
  final letters = _compareLists(ka.$1, kb.$1);
  if (letters != 0) return letters;
  final tones = _compareLists(ka.$2, kb.$2);
  if (tones != 0) return tones;
  return a.compareTo(b);
}

(List<int>, List<int>) _sortKey(String text) {
  final letters = <int>[];
  final tones = <int>[];
  final lower = text.toLowerCase().replaceAll(_combiningMarks, '').trim();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    final (base, tone) = _toneOf[char] ?? (char, 0);
    final rank = _alphabet.indexOf(base);
    // Chữ cái tiếng Việt đứng sau khoảng trắng/số và trước ký tự lạ.
    letters.add(rank >= 0 ? 1000 + rank : (base == ' ' ? 0 : rune + 2000));
    tones.add(tone);
  }
  return (letters, tones);
}

int _compareLists(List<int> a, List<int> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return a.length.compareTo(b.length);
}

/// Có khớp ô tìm kiếm không: so khớp không dấu với các trường chữ, và khớp số
/// với các trường số điện thoại (bỏ khoảng trắng, dấu chấm...).
bool matchesSearch(String query, {List<String?> texts = const [], List<String?> phones = const []}) {
  final q = foldVietnamese(query);
  if (q.isEmpty) return true;
  for (final text in texts) {
    if (text != null && foldVietnamese(text).contains(q)) return true;
  }
  final digits = query.replaceAll(RegExp(r'\D'), '');
  if (digits.isNotEmpty) {
    for (final phone in phones) {
      if (phone != null && phone.replaceAll(RegExp(r'\D'), '').contains(digits)) return true;
    }
  }
  return false;
}
