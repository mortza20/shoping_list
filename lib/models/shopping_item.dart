import 'package:cloud_firestore/cloud_firestore.dart';

class ShoppingItem {
  final String id;
  final String name;
  final String status; // 'pending', 'bought', 'goodIdea', 'rejected'
  final String priority; // 'anytime', 'important', 'urgent'
  final String? imageUrl;
  final String? description;
  final double? estimatedPrice;
  final double? actualPrice;
  final bool moveToPantry;
  final String? category;
  final DateTime createdAt;

  ShoppingItem({
    required this.id,
    required this.name,
    this.status = 'pending',
    this.priority = 'anytime',
    this.imageUrl,
    this.description,
    this.estimatedPrice,
    this.actualPrice,
    this.moveToPantry = false,
    this.category,
    required this.createdAt,
  });

  factory ShoppingItem.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>? ?? {};
    
    // التوافق مع الإصدار القديم
    String currentStatus = 'pending';
    if (data.containsKey('status')) {
      currentStatus = data['status'];
    } else if (data.containsKey('isBought') && data['isBought'] == true) {
      currentStatus = 'bought';
    }

    return ShoppingItem(
      id: doc.id,
      name: data['name'] ?? '',
      status: currentStatus,
      priority: data['priority'] ?? 'anytime',
      imageUrl: data['imageUrl']?.toString().isEmpty ?? true ? null : data['imageUrl'],
      description: data['description']?.toString().isEmpty ?? true ? null : data['description'],
      estimatedPrice: (data['estimatedPrice'] as num?)?.toDouble(),
      actualPrice: (data['actualPrice'] as num?)?.toDouble(),
      moveToPantry: data['moveToPantry'] ?? false,
      category: data['category'],
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'status': status,
      'priority': priority,
      'imageUrl': imageUrl,
      'description': description,
      'estimatedPrice': estimatedPrice,
      'actualPrice': actualPrice,
      'moveToPantry': moveToPantry,
      'category': category,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}

