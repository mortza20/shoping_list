import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

class RecordService {
  static Future<void> addRecord(String listId, String name, double price) async {
    final recordsRef = FirebaseFirestore.instance.collection('lists').doc(listId).collection('records');
    await recordsRef.add({
      'name': name,
      'price': price,
      'timestamp': FieldValue.serverTimestamp(),
    });
    
    // تحديث تاريخ آخر سجل محلياً
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastRecordDate', DateTime.now().millisecondsSinceEpoch);
  }

  static Future<void> checkMonthlyReport(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final lastDateMillis = prefs.getInt('lastRecordDate') ?? 0;
    
    if (lastDateMillis == 0) return;

    final lastDate = DateTime.fromMillisecondsSinceEpoch(lastDateMillis);
    final now = DateTime.now();
    
    if (now.difference(lastDate).inDays >= 30) {
      // إظهار تنبيه للمستخدم
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF2C5364),
          title: const Text('تقريرك الشهري جاهز!', style: TextStyle(color: Colors.white)),
          content: const Text(
            'لقد مر 30 يوماً على آخر سجل مشتريات. يمكنك مراجعة مصروفاتك الشهرية الآن.',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('سأفعل ذلك لاحقاً', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                // هنا يمكن توجيه المستخدم لصفحة التقارير (إذا تم طلبها مستقبلاً)
              },
              child: const Text('عرض التقرير'),
            ),
          ],
        ),
      );
    }
  }
}
