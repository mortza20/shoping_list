import 'package:cloud_firestore/cloud_firestore.dart';

class LibraryService {
  static final CollectionReference _libraryRef = FirebaseFirestore.instance.collection('user_library');

  static Future<void> addToLibrary(String name, String? category) async {
    if (name.isEmpty) return;
    
    final normalizedName = name.trim();
    
    // التحقق مما إذا كان المنتج موجوداً مسبقاً (بحث غير حساس لحالة الأحرف إذا كان بلغة أجنبية، ولكن هنا نركز على العربية)
    final query = await _libraryRef.where('name', isEqualTo: normalizedName).get();
    
    if (query.docs.isEmpty) {
      await _libraryRef.add({
        'name': normalizedName,
        'category': category ?? 'بدون قسم',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  static Stream<List<Map<String, String>>> getSuggestions(String query) {
    if (query.isEmpty) return Stream.value([]);
    
    return _libraryRef
        .where('name', isGreaterThanOrEqualTo: query)
        .where('name', isLessThanOrEqualTo: '$query\uf8ff')
        .limit(5)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
              final data = doc.data() as Map<String, dynamic>;
              return {
                'name': data['name'] as String,
                'category': (data['category'] ?? 'بدون قسم') as String,
              };
            }).toList());
  }
}
