import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart' as intl;
import '../models/shopping_list.dart';
import 'shopping_list_screen.dart';
import 'expenses_details_screen.dart';
import '../services/fcm_service.dart';
import '../services/record_service.dart';

class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  List<String> _savedListIds = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSavedLists();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RecordService.checkMonthlyReport(context);
    });
  }

  Future<void> _loadSavedLists() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedListIds = prefs.getStringList('saved_lists') ?? [];
      
      // توافق مع الإصدار السابق الذي كان يحفظ قائمة واحدة
      final oldListId = prefs.getString('list_id');
      if (oldListId != null && !_savedListIds.contains(oldListId)) {
        _savedListIds.add(oldListId);
        prefs.setStringList('saved_lists', _savedListIds);
        prefs.remove('list_id'); // تنظيف القديم
      }
      
      _isLoading = false;
    });

    try {
      await FCMService.init();
      _setupNotificationListeners();
    } catch (e) {
      debugPrint("FCM Init Error: $e");
    }

    // الاشتراك في القوائم الموجودة
    for (var id in _savedListIds) {
      await FCMService.subscribeToList(id);
    }
  }

  void _setupNotificationListeners() {
    // التعامل مع النقر عند فتح التطبيق من حالة الإنهاء
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) _handleNotificationClick(message);
    });

    // التعامل مع النقر والتطبيق في الخلفية
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationClick);
  }

  void _handleNotificationClick(RemoteMessage message) {
    final listId = message.data['listId'];
    final itemId = message.data['itemId'];
    
    if (listId != null) {
      // جلب اسم القائمة أولاً
      FirebaseFirestore.instance.collection('lists').doc(listId).get().then((doc) {
        if (doc.exists) {
          final name = doc.data()?['name'] ?? 'قائمة التسوق';
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ShoppingListScreen(
                listId: listId, 
                initialName: name,
                highlightItemId: itemId,
              ),
            ),
          );
        }
      });
    }
  }

  Future<void> _removeListFromDevice(String id) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedListIds.remove(id);
      prefs.setStringList('saved_lists', _savedListIds);
    });
    await FCMService.unsubscribeFromList(id);
  }

  Future<void> _deleteListPermanently(String id) async {
    try {
      // 1. حذف جميع العناصر داخل القائمة
      final itemsRef = FirebaseFirestore.instance.collection('lists').doc(id).collection('items');
      final items = await itemsRef.get();
      for (var doc in items.docs) {
        await doc.reference.delete();
      }
      
      // 2. حذف القائمة نفسها
      await FirebaseFirestore.instance.collection('lists').doc(id).delete();
      
      // 3. إزالتها من الهاتف
      await _removeListFromDevice(id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('حدث خطأ أثناء الحذف: $e')));
      }
    }
  }

  void _showCreateDialog() {
    final nameController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: const Text('قائمة جديدة', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: nameController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'اسم القائمة (مثال: مقاضي البيت)',
            hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
            filled: true,
            fillColor: Colors.black26,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00C9FF), foregroundColor: Colors.black),
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isEmpty) return;
              
              Navigator.pop(context);
              final newId = const Uuid().v4().replaceAll('-', '').substring(0, 6).toUpperCase();
              
              // حفظ القائمة في فايربيس
              await FirebaseFirestore.instance.collection('lists').doc(newId).set({
                'name': name,
                'createdAt': FieldValue.serverTimestamp(),
              });
              
              // إضافتها للهاتف
              final prefs = await SharedPreferences.getInstance();
              _savedListIds.add(newId);
              await prefs.setStringList('saved_lists', _savedListIds);
              
              await FCMService.subscribeToList(newId);

              setState(() {});
              _navigateToList(newId, name);
            },
            child: const Text('إنشاء'),
          ),
        ],
      ),
    );
  }

  void _showJoinDialog() {
    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: const Text('الانضمام لقائمة', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: codeController,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: Colors.white, letterSpacing: 2),
          decoration: InputDecoration(
            hintText: 'كود القائمة (مثال: A1B2C3)',
            hintStyle: TextStyle(color: Colors.white.withOpacity(0.5), letterSpacing: 0),
            filled: true,
            fillColor: Colors.black26,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF92FE9D), foregroundColor: Colors.black),
            onPressed: () async {
              final code = codeController.text.trim().toUpperCase();
              if (code.isEmpty) return;
              
              Navigator.pop(context);
              
              // التحقق من وجود القائمة
              final doc = await FirebaseFirestore.instance.collection('lists').doc(code).get();
              if (!doc.exists) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الكود غير صحيح، القائمة غير موجودة!')));
                return;
              }
              
              if (!_savedListIds.contains(code)) {
                final prefs = await SharedPreferences.getInstance();
                _savedListIds.add(code);
                await prefs.setStringList('saved_lists', _savedListIds);
                await FCMService.subscribeToList(code);
                setState(() {});
              }
              
              _navigateToList(code, doc.data()?['name'] ?? 'قائمة بدون اسم');
            },
            child: const Text('انضمام'),
          ),
        ],
      ),
    );
  }

  void _navigateToList(String listId, String listName) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ShoppingListScreen(listId: listId, initialName: listName),
      ),
    );
    // تحديث الشاشة عند العودة لتحديث عداد الإشعارات
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2C5364),
        elevation: 0,
        title: const Text('قوائمي', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          _buildGlobalSpentTotal(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadSavedLists,
              color: const Color(0xFF00C9FF),
              backgroundColor: const Color(0xFF2C5364),
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF00C9FF)))
                : _savedListIds.isEmpty
                  ? SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: Container(
                        height: MediaQuery.of(context).size.height * 0.7,
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.shopping_cart_outlined, size: 80, color: Colors.white.withOpacity(0.1)),
                            const SizedBox(height: 16),
                            const Text('لا توجد قوائم حالياً', style: TextStyle(color: Colors.white54, fontSize: 18)),
                            const Text('ابدأ بإنشاء قائمة جديدة أو الانضمام لقائمة', style: TextStyle(color: Colors.white24, fontSize: 14)),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                      itemCount: _savedListIds.length,
                      itemBuilder: (context, index) {
                        final listId = _savedListIds[index];
                        return FutureBuilder<DocumentSnapshot>(
                          future: FirebaseFirestore.instance.collection('lists').doc(listId).get(),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting) return const SizedBox();
                            final doc = snapshot.data;
                            if (doc == null || !doc.exists) {
                              return Card(
                                color: Colors.red.withOpacity(0.2),
                                margin: const EdgeInsets.only(bottom: 16),
                                child: ListTile(
                                  title: const Text('قائمة محذوفة', style: TextStyle(color: Colors.white)),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete, color: Colors.red),
                                    onPressed: () => _removeListFromDevice(listId),
                                  ),
                                ),
                              );
                            }
                            
                            final listData = ShoppingListModel.fromFirestore(doc);
                            
                            return Card(
                              color: const Color(0xFF2A2D34),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                              margin: const EdgeInsets.only(bottom: 16),
                              elevation: 4,
                              child: InkWell(
                                onTap: () => _navigateToList(listId, listData.name),
                                onLongPress: () {
                                  showDialog(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      backgroundColor: const Color(0xFF2C5364),
                                      title: const Row(
                                        children: [
                                          Icon(Icons.warning_amber_rounded, color: Colors.red),
                                          SizedBox(width: 10),
                                          Text('تنبيه خطير!', style: TextStyle(color: Colors.red)),
                                        ],
                                      ),
                                      content: Text('هل أنت متأكد أنك تريد حذف قائمة "${listData.name}" نهائياً من السيرفر؟\n\nسيتم حذفها من هاتفك وهاتف زوجتك / زوجك ولا يمكن استرجاعها.', style: const TextStyle(color: Colors.white70)),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                          onPressed: () {
                                            Navigator.pop(context);
                                            _deleteListPermanently(listId);
                                          },
                                          child: const Text('حذف نهائي 🗑️', style: TextStyle(color: Colors.white)),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(15),
                                child: Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: ListTile(
                                    leading: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(color: const Color(0xFF2C5364), borderRadius: BorderRadius.circular(10)),
                                      child: const Icon(Icons.shopping_cart, color: Color(0xFF00C9FF)),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(child: Text(listData.name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))),
                                        _buildUnreadBadge(listId),
                                      ],
                                    ),
                                    subtitle: Text('كود القائمة: $listId', style: const TextStyle(color: Color(0xFF92FE9D))),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.notifications_active_outlined, color: Colors.orangeAccent),
                                          tooltip: 'إرسال تنبيه تسوق',
                                          onPressed: () => _showShoppingStatusDialog(listId, listData.name),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.close, color: Colors.grey),
                                          tooltip: 'إزالة القائمة من الجهاز',
                                          onPressed: () {
                                            showDialog(
                                              context: context,
                                              builder: (context) => AlertDialog(
                                                backgroundColor: const Color(0xFF2C5364),
                                                title: const Text('إزالة القائمة', style: TextStyle(color: Colors.white)),
                                                content: const Text('هل تريد إزالة هذه القائمة من هاتفك؟ (لن يتم مسحها من السيرفر)', style: TextStyle(color: Colors.white70)),
                                                actions: [
                                                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
                                                  TextButton(
                                                    onPressed: () {
                                                      Navigator.pop(context);
                                                      _removeListFromDevice(listId);
                                                    },
                                                    child: const Text('إزالة', style: TextStyle(color: Colors.red)),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Expanded(
              child: FloatingActionButton.extended(
                heroTag: 'join',
                onPressed: _showJoinDialog,
                backgroundColor: const Color(0xFF92FE9D),
                foregroundColor: Colors.black,
                icon: const Icon(Icons.group_add),
                label: const Text('انضمام إلى قائمة', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FloatingActionButton.extended(
                heroTag: 'create',
                onPressed: _showCreateDialog,
                backgroundColor: const Color(0xFF00C9FF),
                foregroundColor: Colors.black,
                icon: const Icon(Icons.add),
                label: const Text('إنشاء قائمة', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlobalSpentTotal() {
    if (_savedListIds.isEmpty) return const SizedBox();

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ExpensesDetailsScreen(listIds: _savedListIds)),
        ).then((_) => setState(() {}));
      },
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF2C5364), Color(0xFF203A43)]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))],
        ),
        child: Column(
          children: [
            const Text('إجمالي المصروف لجميع القوائم', style: TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 8),
            FutureBuilder<double>(
              future: _calculateGlobalTotal(),
              builder: (context, snapshot) {
                final total = snapshot.data ?? 0;
                final nf = intl.NumberFormat('#,###');
                return Text(
                  '${nf.format(total)} دينار',
                  style: const TextStyle(color: Color(0xFF92FE9D), fontSize: 28, fontWeight: FontWeight.bold),
                );
              },
            ),
            const Text('اضغط لعرض التفاصيل 📊', style: TextStyle(color: Colors.white38, fontSize: 10)),
          ],
        ),
      ),
    );
  }

  Future<double> _calculateGlobalTotal() async {
    double total = 0;
    for (var listId in _savedListIds) {
      final records = await FirebaseFirestore.instance.collection('lists').doc(listId).collection('records').get();
      for (var doc in records.docs) {
        final data = doc.data();
        total += (data['price'] ?? 0).toDouble();
      }
    }
    return total;
  }

  void _showShoppingStatusDialog(String listId, String listName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: Text('حالة التسوق: $listName', style: const TextStyle(color: Colors.white)),
        content: const Text('هل تريد إرسال تنبيه للعائلة بحالة تسوقك؟', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await FCMService.sendNotificationToList(listId, listName, "أنا أتسوق حالياً، هل تحتاجون شيئاً؟ 🛒");
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال تنبيه بدء التسوق')));
            },
            child: const Text('بدء التسوق 🛒', style: TextStyle(color: Colors.orangeAccent)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await FCMService.sendNotificationToList(listId, listName, "انتهيت من التسوق ✅");
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال تنبيه إنهاء التسوق')));
            },
            child: const Text('إنهاء التسوق ✅', style: TextStyle(color: Color(0xFF92FE9D))),
          ),
        ],
      ),
    );
  }

  Widget _buildUnreadBadge(String listId) {
    return FutureBuilder<SharedPreferences>(
      future: SharedPreferences.getInstance(),
      builder: (context, prefsSnapshot) {
        if (!prefsSnapshot.hasData) return const SizedBox();
        
        final lastSeen = prefsSnapshot.data!.getInt('lastSeen_$listId') ?? 0;
        
        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('lists')
              .doc(listId)
              .collection('items')
              .where('createdAt', isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(lastSeen))
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData || snapshot.data == null) {
              return const SizedBox();
            }
            
            final docs = snapshot.data!.docs;
            if (docs.isEmpty) return const SizedBox();

            final count = docs.length;
            return Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
              child: Text(
                '$count',
                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
              ),
            );
          },
        );
      },
    );
  }
}
