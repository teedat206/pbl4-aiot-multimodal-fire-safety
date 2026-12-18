import 'dart:js_interop';

@JS('window.localStorage.getItem')
external JSString? _lsGetItem(JSString key);

@JS('window.localStorage.setItem')
external void _lsSetItem(JSString key, JSString value);

@JS('window.localStorage.removeItem')
external void _lsRemoveItem(JSString key);

@JS('window.localStorage.clear')
external void _lsClear();

/// Triển khai lưu trữ bền vững trên trình duyệt bằng `window.localStorage`
/// (tương thích hoàn toàn cả dart2js và Wasm, có try/catch chống lỗi private mode).
String? storageRead(String key) {
  try {
    return _lsGetItem(key.toJS)?.toDart;
  } catch (_) {
    return null;
  }
}

void storageWrite(String key, String value) {
  try {
    _lsSetItem(key.toJS, value.toJS);
  } catch (_) {
    // Bỏ qua nếu trình duyệt chặn localStorage (strict private mode)
  }
}

void storageDelete(String key) {
  try {
    _lsRemoveItem(key.toJS);
  } catch (_) {
    // Bỏ qua nếu trình duyệt chặn localStorage
  }
}

void storageClearAll() {
  try {
    _lsClear();
  } catch (_) {
    // Bỏ qua
  }
}
