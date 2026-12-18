/// Fallback lưu trữ trên RAM cho môi trường non-Web (VM unit test / desktop / mobile).
final Map<String, String> _memoryStorage = <String, String>{};

String? storageRead(String key) => _memoryStorage[key];

void storageWrite(String key, String value) {
  _memoryStorage[key] = value;
}

void storageDelete(String key) {
  _memoryStorage.remove(key);
}

void storageClearAll() {
  _memoryStorage.clear();
}
