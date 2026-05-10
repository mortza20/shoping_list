import 'package:cloud_firestore/cloud_firestore.dart';

class ShoppingListModel {
  final String id;
  final String name;
  final DateTime createdAt;

  ShoppingListModel({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  factory ShoppingListModel.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>? ?? {};
    return ShoppingListModel(
      id: doc.id,
      name: data['name'] ?? 'قائمة بدون اسم',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
