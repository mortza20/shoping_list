import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

class ExpensesDetailsScreen extends StatefulWidget {
  final List<String> listIds;

  const ExpensesDetailsScreen({super.key, required this.listIds});

  @override
  State<ExpensesDetailsScreen> createState() => _ExpensesDetailsScreenState();
}

class _ExpensesDetailsScreenState extends State<ExpensesDetailsScreen> {
  final nf = intl.NumberFormat('#,###');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2C5364),
        title: const Text('تفاصيل المصروفات', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: widget.listIds.isEmpty
          ? const Center(child: Text('لا توجد مصروفات مسجلة', style: TextStyle(color: Colors.white54)))
          : StreamBuilder<List<QueryDocumentSnapshot>>(
              stream: _getCombinedRecordsStream(),
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Center(child: Text('حدث خطأ ما', style: TextStyle(color: Colors.white)));
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Color(0xFF00C9FF)));

                final records = snapshot.data ?? [];
                if (records.isEmpty) return const Center(child: Text('لا توجد مشتريات مسجلة حتى الآن', style: TextStyle(color: Colors.white54)));

                records.sort((a, b) {
                  final tsA = (a.data() as Map)['timestamp'] as Timestamp?;
                  final tsB = (b.data() as Map)['timestamp'] as Timestamp?;
                  if (tsA == null) return 1;
                  if (tsB == null) return -1;
                  return tsB.compareTo(tsA);
                });

                double grandTotal = 0;
                for (var doc in records) {
                  grandTotal += ((doc.data() as Map)['price'] ?? 0).toDouble();
                }

                return Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF2C5364), Color(0xFF203A43)]),
                        border: const Border(bottom: BorderSide(color: Colors.white10)),
                      ),
                      child: Column(
                        children: [
                          const Text('إجمالي ما تم إنفاقه', style: TextStyle(color: Colors.white70, fontSize: 14)),
                          Text('${nf.format(grandTotal)} دينار', 
                            style: const TextStyle(color: Color(0xFF92FE9D), fontSize: 32, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 100),
                        itemCount: records.length,
                        itemBuilder: (context, index) {
                          final doc = records[index];
                          final data = doc.data() as Map<String, dynamic>;
                          final name = data['name'] ?? 'بدون اسم';
                          final price = (data['price'] ?? 0).toDouble();
                          final timestamp = data['timestamp'] as Timestamp?;
                          final dateStr = timestamp != null 
                              ? intl.DateFormat('yyyy/MM/dd HH:mm').format(timestamp.toDate()) 
                              : 'تاريخ غير معروف';

                          return Dismissible(
                            key: Key(doc.id),
                            direction: DismissDirection.horizontal,
                            background: _buildDismissBackground(true), // تعديل (يمين)
                            secondaryBackground: _buildDismissBackground(false), // حذف (يسار)
                            confirmDismiss: (direction) async {
                              if (direction == DismissDirection.endToStart) {
                                return await _showDeleteConfirmDialog(context, name);
                              } else {
                                _showEditPriceDialog(context, doc, name, price);
                                return false; // لا نحذف عند التعديل
                              }
                            },
                            onDismissed: (direction) {
                              if (direction == DismissDirection.endToStart) {
                                doc.reference.delete();
                              }
                            },
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                              decoration: BoxDecoration(color: const Color(0xFF2A2D34), borderRadius: BorderRadius.circular(12)),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFF1E1E1E),
                                  child: Icon(Icons.receipt_long, color: Color(0xFF00C9FF), size: 20),
                                ),
                                title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text(dateStr, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                                trailing: Text('${nf.format(price)} دينار', 
                                  style: const TextStyle(color: Color(0xFF92FE9D), fontWeight: FontWeight.bold)),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildDismissBackground(bool isEdit) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: isEdit ? Colors.orange : Colors.red,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: isEdit ? Alignment.centerLeft : Alignment.centerRight,
      child: Icon(isEdit ? Icons.edit : Icons.delete, color: Colors.white),
    );
  }

  Future<bool?> _showDeleteConfirmDialog(BuildContext context, String name) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: const Text('حذف السجل', style: TextStyle(color: Colors.white)),
        content: Text('هل أنت متأكد من حذف "$name" من سجل المصروفات؟', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
  }

  void _showEditPriceDialog(BuildContext context, QueryDocumentSnapshot doc, String name, double currentPrice) {
    final controller = TextEditingController(text: currentPrice.toInt().toString());
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: Text('تعديل سعر $name', style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(labelText: 'السعر الجديد', labelStyle: TextStyle(color: Colors.white70)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () {
              final newPrice = double.tryParse(controller.text);
              if (newPrice != null) {
                doc.reference.update({'price': newPrice});
                Navigator.pop(context);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Stream<List<QueryDocumentSnapshot>> _getCombinedRecordsStream() {
    return FirebaseFirestore.instance.collectionGroup('records').snapshots().map((snapshot) {
      return snapshot.docs.where((doc) {
        final pathSegments = doc.reference.path.split('/');
        if (pathSegments.length >= 2 && pathSegments[0] == 'lists') {
          return widget.listIds.contains(pathSegments[1]);
        }
        return false;
      }).toList();
    });
  }
}
