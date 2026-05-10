import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class PantryScreen extends StatelessWidget {
  final String listId;
  final String listName;

  const PantryScreen({super.key, required this.listId, required this.listName});

  @override
  Widget build(BuildContext context) {
    final pantryRef = FirebaseFirestore.instance.collection('lists').doc(listId).collection('pantry');

    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2C5364),
        title: Text('خزانة $listName', style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: pantryRef.orderBy('addedAt', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('حدث خطأ', style: TextStyle(color: Colors.white)));
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inventory_2_outlined, size: 80, color: Colors.white.withOpacity(0.2)),
                  const SizedBox(height: 16),
                  const Text('الخزانة فارغة حالياً', style: TextStyle(color: Colors.white54, fontSize: 18)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              final name = data['name'] ?? '';
              final category = data['category'];

              return Card(
                color: const Color(0xFF2A2D34),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF2C5364),
                    child: Icon(Icons.check, color: Color(0xFF92FE9D)),
                  ),
                  title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: category != null ? Text(category, style: const TextStyle(color: Colors.white54, fontSize: 12)) : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.add_shopping_cart, color: Color(0xFF00C9FF)),
                        tooltip: 'إعادة لقائمة التسوق',
                        onPressed: () => _returnToShoppingList(context, docs[index].id, name, category),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        onPressed: () => docs[index].reference.delete(),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _returnToShoppingList(BuildContext context, String docId, String name, String? category) async {
    final listRef = FirebaseFirestore.instance.collection('lists').doc(listId);
    
    // 1. إضافة لقائمة التسوق
    await listRef.collection('items').add({
      'name': name,
      'category': category,
      'status': 'pending',
      'priority': 'anytime',
      'createdAt': FieldValue.serverTimestamp(),
    });

    // 2. حذف من الخزانة
    await listRef.collection('pantry').doc(docId).delete();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تمت إعادة $name إلى قائمة التسوق')),
      );
    }
  }
}
