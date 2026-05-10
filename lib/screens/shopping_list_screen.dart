import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart' as intl;
import '../models/shopping_item.dart';
import '../services/fcm_service.dart';
import '../services/library_service.dart';
import '../services/record_service.dart';
import 'pantry_screen.dart';

class ShoppingListScreen extends StatefulWidget {
  final String listId;
  final String initialName;
  final String? highlightItemId;
  
  const ShoppingListScreen({super.key, required this.listId, required this.initialName, this.highlightItemId});

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen> {
  late CollectionReference _itemsRef;
  late DocumentReference _listRef;
  String? _currentlyHighlightedId;
  final nf = intl.NumberFormat('#,###');

  Widget _buildBadge(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      margin: const EdgeInsets.only(top: 4, left: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _saveLastSeen();
    super.dispose();
  }

  Future<void> _saveLastSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastSeen_${widget.listId}', DateTime.now().millisecondsSinceEpoch);
  }

  @override
  void initState() {
    super.initState();
    _listRef = FirebaseFirestore.instance.collection('lists').doc(widget.listId);
    _itemsRef = _listRef.collection('items');
    
    if (widget.highlightItemId != null && widget.highlightItemId!.isNotEmpty) {
      _currentlyHighlightedId = widget.highlightItemId;
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _currentlyHighlightedId = null);
        }
      });
    }
  }

  Future<void> _deleteItem(String id) async {
    await _itemsRef.doc(id).delete();
  }

  Future<void> _editListName() async {
    final nameController = TextEditingController(text: widget.initialName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: const Text('تعديل اسم القائمة', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: nameController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.black26,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final newName = nameController.text.trim();
              if (newName.isNotEmpty) {
                await _listRef.update({'name': newName});
              }
              if (mounted) Navigator.pop(context);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _showAddItemDialog() {
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    final descController = TextEditingController();
    final priceController = TextEditingController();
    final categoryController = TextEditingController();
    String selectedPriority = 'anytime';
    bool moveToPantry = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text('إضافة غرض جديد', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: MediaQuery.of(context).size.width * 0.9,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RawAutocomplete<Map<String, String>>(
                    optionsBuilder: (TextEditingValue textEditingValue) async {
                      if (textEditingValue.text.isEmpty) return const Iterable<Map<String, String>>.empty();
                      final results = await LibraryService.getSuggestions(textEditingValue.text).first;
                      return results;
                    },
                    displayStringForOption: (option) => option['name']!,
                    onSelected: (option) {
                      nameController.text = option['name']!;
                      setState(() {});
                    },
                    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                      if (nameController.text != controller.text && nameController.text.isNotEmpty) {
                        controller.text = nameController.text;
                      }
                      return TextField(
                        controller: controller,
                        focusNode: focusNode,
                        style: const TextStyle(color: Colors.white),
                        onChanged: (val) => nameController.text = val,
                        decoration: InputDecoration(
                          labelText: 'اسم الغرض*',
                          labelStyle: const TextStyle(color: Colors.grey),
                          filled: true,
                          fillColor: Colors.black26,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                      );
                    },
                    optionsViewBuilder: (context, onSelected, options) {
                      return Align(
                        alignment: Alignment.topRight,
                        child: Material(
                          elevation: 4.0,
                          color: const Color(0xFF2C5364),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: MediaQuery.of(context).size.width * 0.7,
                            constraints: const BoxConstraints(maxHeight: 200),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              itemCount: options.length,
                              itemBuilder: (BuildContext context, int index) {
                                final option = options.elementAt(index);
                                return ListTile(
                                  title: Text(option['name']!, style: const TextStyle(color: Colors.white)),
                                  onTap: () => onSelected(option),
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: priceController,
                    style: const TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'سعر تقديري',
                      labelStyle: const TextStyle(color: Colors.grey),
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: descController,
                    style: const TextStyle(color: Colors.white),
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'وصف إضافي',
                      labelStyle: const TextStyle(color: Colors.grey),
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: urlController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'رابط الصورة',
                      labelStyle: const TextStyle(color: Colors.grey),
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('درجة الضرورة:', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: selectedPriority,
                    dropdownColor: const Color(0xFF2C5364),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'anytime', child: Text('شراء في أي وقت 🛒')),
                      DropdownMenuItem(value: 'important', child: Text('ضروري ⚠️')),
                      DropdownMenuItem(value: 'urgent', child: Text('مستعجل جداً 🚨')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => selectedPriority = value);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00C9FF), foregroundColor: Colors.black),
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;

                final item = ShoppingItem(
                  id: '',
                  name: name,
                  imageUrl: urlController.text.trim().isEmpty ? null : urlController.text.trim(),
                  description: descController.text.trim().isEmpty ? null : descController.text.trim(),
                  estimatedPrice: double.tryParse(priceController.text),
                  category: null,
                  moveToPantry: false, // Default false now
                  priority: selectedPriority,
                  status: 'pending',
                  createdAt: DateTime.now(),
                );

                final docRef = await _itemsRef.add(item.toMap());
                LibraryService.addToLibrary(name, null);
                FCMService.sendNotificationToList(widget.listId, widget.initialName, 'تم إضافة غرض جديد: $name', itemId: docRef.id);

                if (mounted) Navigator.pop(context);
              },
              child: const Text('إضافة الغرض', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  List<InlineSpan> _buildTextSpans(String text) {
    final regExp = RegExp(r'(https?://[^\s]+)');
    final matches = regExp.allMatches(text);
    
    if (matches.isEmpty) {
      return [TextSpan(text: text, style: const TextStyle(color: Colors.white))];
    }
    
    final List<InlineSpan> spans = [];
    int lastMatchEnd = 0;
    
    for (final match in matches) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(
          text: text.substring(lastMatchEnd, match.start),
          style: const TextStyle(color: Colors.white),
        ));
      }
      
      final link = match.group(0)!;
      spans.add(
        TextSpan(
          text: link,
          style: const TextStyle(color: Color(0xFF00C9FF), decoration: TextDecoration.underline),
          recognizer: TapGestureRecognizer()..onTap = () async {
            final uri = Uri.parse(link);
            if (await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
        ),
      );
      
      lastMatchEnd = match.end;
    }
    
    if (lastMatchEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastMatchEnd),
        style: const TextStyle(color: Colors.white),
      ));
    }
    
    return spans;
  }

  void _showDescriptionDialog(String itemName, String description) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Text('وصف "$itemName"', style: const TextStyle(color: Colors.white, fontSize: 18)),
        content: RichText(
          text: TextSpan(
            children: _buildTextSpans(description),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق', style: TextStyle(color: Color(0xFF00C9FF))),
          ),
        ],
      ),
    );
  }

  void _showItemOptions(ShoppingItem item) {
    final nameController = TextEditingController(text: item.name);
    final urlController = TextEditingController(text: item.imageUrl ?? '');
    final descController = TextEditingController(text: item.description ?? '');
    final priceController = TextEditingController(text: item.estimatedPrice?.toString() ?? '');
    String currentPriority = item.priority;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 20,
            left: 20, right: 20, top: 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('تعديل العنصر', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                TextField(
                  controller: nameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'اسم الغرض',
                    labelStyle: const TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: priceController,
                  style: const TextStyle(color: Colors.white),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'سعر تقديري',
                    labelStyle: const TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: descController,
                  style: const TextStyle(color: Colors.white),
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'الوصف',
                    labelStyle: const TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: urlController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'رابط الصورة',
                    labelStyle: const TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 15),
                const Text('درجة الضرورة:', style: TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: currentPriority,
                  dropdownColor: const Color(0xFF2C5364),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'anytime', child: Text('شراء في أي وقت 🛒')),
                    DropdownMenuItem(value: 'important', child: Text('ضروري ⚠️')),
                    DropdownMenuItem(value: 'urgent', child: Text('مستعجل جداً 🚨')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => currentPriority = value);
                  },
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00C9FF), foregroundColor: Colors.black),
                      onPressed: () async {
                        await _itemsRef.doc(item.id).update({
                          'name': nameController.text.trim(),
                          'imageUrl': urlController.text.trim().isEmpty ? null : urlController.text.trim(),
                          'description': descController.text.trim().isEmpty ? null : descController.text.trim(),
                          'priority': currentPriority,
                          'estimatedPrice': double.tryParse(priceController.text),
                        });

                        FCMService.sendNotificationToList(widget.listId, widget.initialName, 'تعديل تفاصيل: ${nameController.text.trim()}', itemId: item.id);
                        if (mounted) Navigator.pop(context);
                      },
                      child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<double?> _showActualPriceDialog(String name, double? estimated) async {
    final controller = TextEditingController(text: estimated?.toString() ?? '');
    return showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C5364),
        title: Text('السعر الحقيقي لـ $name', style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(labelText: 'أدخل السعر المدفوع', labelStyle: TextStyle(color: Colors.white70)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, estimated), child: const Text('تخطي')),
          ElevatedButton(onPressed: () => Navigator.pop(context, double.tryParse(controller.text)), child: const Text('حفظ')),
        ],
      ),
    );
  }

  Future<void> _moveToPantry(String itemId, String name, String? category, double? estimated, double? actual) async {
    await _listRef.collection('pantry').add({
      'name': name, 
      'category': category, 
      'estimatedPrice': estimated,
      'actualPrice': actual,
      'addedAt': FieldValue.serverTimestamp()
    });
    await _itemsRef.doc(itemId).delete();
  }

  Widget _buildStatusChip(String statusValue, String label, IconData icon, Color color, String currentStatus, Function(String) onSelected) {
    final isSelected = currentStatus == statusValue;
    return ActionChip(
      backgroundColor: isSelected ? color.withOpacity(0.2) : Colors.black26,
      avatar: Icon(icon, color: isSelected ? color : Colors.grey, size: 18),
      label: Text(label, style: TextStyle(color: isSelected ? color : Colors.white70)),
      onPressed: () => onSelected(statusValue),
    );
  }

  void _copyListCode() {
    Clipboard.setData(ClipboardData(text: widget.listId));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الكود!')));
  }

  void _showStatusSwipeDialog(ShoppingItem item) {
    String selectedStatus = item.status;
    bool localMoveToPantry = item.moveToPantry;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: Text('تحديث حالة "${item.name}"', style: const TextStyle(color: Colors.white, fontSize: 16)),
          content: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildStatusChip('pending', 'قيد الانتظار', Icons.access_time, Colors.grey, selectedStatus, (val) => setDialogState(() => selectedStatus = val)),
              _buildStatusChip('bought', 'تم الشراء', Icons.check_circle, const Color(0xFF92FE9D), selectedStatus, (val) => setDialogState(() => selectedStatus = val)),
              _buildStatusChip('goodIdea', 'فكرة جيدة', Icons.lightbulb, Colors.amber, selectedStatus, (val) => setDialogState(() => selectedStatus = val)),
              _buildStatusChip('rejected', 'مرفوض', Icons.cancel, Colors.redAccent, selectedStatus, (val) => setDialogState(() => selectedStatus = val)),
              
              const Divider(color: Colors.white10, height: 20),
              
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.inventory_2, color: localMoveToPantry ? const Color(0xFF00C9FF) : Colors.grey),
                title: const Text('نقل إلى الخزانة عند الشراء', style: TextStyle(color: Colors.white, fontSize: 13)),
                trailing: Switch(
                  value: localMoveToPantry,
                  activeColor: const Color(0xFF00C9FF),
                  onChanged: (val) async {
                    // تحديث الحالة محلياً وفورياً في النافذة
                    setDialogState(() {
                      localMoveToPantry = val;
                    });
                    // التحديث في قاعدة البيانات
                    await _itemsRef.doc(item.id).update({'moveToPantry': val});
                  },
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final newStatus = selectedStatus;
                
                if (newStatus == item.status) {
                  Navigator.pop(context);
                  return;
                }

                double? newActualPrice = item.actualPrice;
                if (newStatus == 'bought') {
                  newActualPrice = await _showActualPriceDialog(item.name, item.estimatedPrice);
                  if (newActualPrice != null) {
                    RecordService.addRecord(widget.listId, item.name, newActualPrice);
                  }
                }

                await _itemsRef.doc(item.id).update({
                  'status': newStatus,
                  'actualPrice': newActualPrice,
                });

                // استخدام الحالة الحالية في النافذة للتأكد من النقل
                if (newStatus == 'bought' && localMoveToPantry) {
                  await _moveToPantry(item.id, item.name, null, item.estimatedPrice, newActualPrice);
                }

                FCMService.sendNotificationToList(widget.listId, widget.initialName, 'تغيير حالة "${item.name}" إلى ${newStatus == 'bought' ? 'تم الشراء' : newStatus}', itemId: item.id);
                if (mounted) Navigator.pop(context);
              },
              child: const Text('تحديث'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF2C5364),
        toolbarHeight: 100,
        title: StreamBuilder<DocumentSnapshot>(
          stream: _listRef.snapshots(),
          builder: (context, snapshot) {
            String title = widget.initialName;
            int count = 0;
            if (snapshot.hasData && snapshot.data != null && snapshot.data!.exists) {
              final data = snapshot.data!.data() as Map<String, dynamic>?;
              if (data != null) {
                title = data['name'] ?? title;
                count = (data['tokens'] as List?)?.length ?? 0;
              }
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
                    IconButton(icon: const Icon(Icons.edit, size: 18), onPressed: _editListName),
                  ],
                ),
                GestureDetector(onTap: _copyListCode, child: Text('الكود: ${widget.listId}', style: const TextStyle(fontSize: 12, color: Color(0xFF92FE9D)))),
                Text('$count مشاركين', style: const TextStyle(fontSize: 10, color: Colors.white54)),
              ],
            );
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantryScreen(listId: widget.listId, listName: widget.initialName))),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _itemsRef.orderBy('createdAt', descending: true).snapshots(),
        builder: (context, itemsSnapshot) {
          return StreamBuilder<QuerySnapshot>(
            stream: _listRef.collection('pantry').snapshots(),
            builder: (context, pantrySnapshot) {
              return StreamBuilder<QuerySnapshot>(
                stream: _listRef.collection('records').snapshots(),
                builder: (context, recordsSnapshot) {
                  if (itemsSnapshot.hasError || pantrySnapshot.hasError || recordsSnapshot.hasError) 
                    return const Center(child: Text('حدث خطأ في جلب البيانات', style: TextStyle(color: Colors.white)));
                  
                  if (itemsSnapshot.connectionState == ConnectionState.waiting) 
                    return const Center(child: CircularProgressIndicator());

                  final items = itemsSnapshot.data?.docs ?? [];
                  
                  double remaining = 0;
                  double spent = 0;

                  for (var doc in items) {
                    final item = ShoppingItem.fromFirestore(doc);
                    if (item.status != 'bought' && item.status != 'rejected') {
                      remaining += item.estimatedPrice ?? 0;
                    }
                  }

                  final records = recordsSnapshot.data?.docs ?? [];
                  for (var doc in records) {
                    final data = doc.data() as Map<String, dynamic>?;
                    if (data != null) {
                      spent += (data['price'] ?? 0).toDouble();
                    }
                  }

                  return Column(
                    children: [
                      _buildTotalsHeader(remaining, spent),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.only(bottom: 100),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final item = ShoppingItem.fromFirestore(items[index]);
                            final isBought = item.status == 'bought';
                            final isRejected = item.status == 'rejected';
                            final isGoodIdea = item.status == 'goodIdea';
                            
                            return Dismissible(
                              key: Key('swipe_${item.id}'),
                              direction: DismissDirection.horizontal,
                              background: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                decoration: BoxDecoration(color: const Color(0xFF92FE9D), borderRadius: BorderRadius.circular(15)),
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                child: const Row(
                                  children: [
                                    Icon(Icons.swipe_right, color: Colors.black),
                                    SizedBox(width: 10),
                                    Text('تحديث الحالة', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                              secondaryBackground: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(15)),
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 20),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text('حذف', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    SizedBox(width: 10),
                                    Icon(Icons.delete_sweep, color: Colors.white),
                                  ],
                                ),
                              ),
                              confirmDismiss: (direction) async {
                                if (direction == DismissDirection.startToEnd) {
                                  _showStatusSwipeDialog(item);
                                  return false;
                                } else {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      backgroundColor: const Color(0xFF1E1E1E),
                                      title: const Text('حذف العنصر', style: TextStyle(color: Colors.white)),
                                      content: Text('هل أنت متأكد من حذف "${item.name}"؟', style: const TextStyle(color: Colors.white70)),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
                                        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف', style: TextStyle(color: Colors.red))),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) {
                                    await _deleteItem(item.id);
                                    return true;
                                  }
                                  return false;
                                }
                              },
                              child: Card(
                                color: const Color(0xFF2A2D34),
                                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                  side: BorderSide(
                                    color: isBought ? Colors.green.withOpacity(0.5) : Colors.transparent,
                                    width: 1,
                                  ),
                                ),
                                child: ListTile(
                                  leading: item.imageUrl != null 
                                      ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(item.imageUrl!, width: 45, height: 45, fit: BoxFit.cover)) 
                                      : null,
                                  title: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name, 
                                        style: TextStyle(
                                          color: isBought ? Colors.green : (isRejected ? Colors.redAccent : (isGoodIdea ? Colors.amber : Colors.white)),
                                          fontWeight: isBought ? FontWeight.normal : FontWeight.bold,
                                          decoration: (isBought || isRejected) ? TextDecoration.lineThrough : null,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: [
                                          if (item.status == 'bought') _buildBadge('تم الشراء', Icons.check_circle, Colors.green),
                                          if (item.status == 'goodIdea') _buildBadge('فكرة جيدة', Icons.lightbulb, Colors.amber),
                                          if (item.status == 'rejected') _buildBadge('مرفوض', Icons.cancel, Colors.redAccent),
                                          if (item.status == 'pending') _buildBadge('قيد الانتظار', Icons.access_time, Colors.grey),
                                          
                                          if (item.priority == 'urgent') _buildBadge('مستعجل جداً', Icons.priority_high, Colors.red),
                                          if (item.priority == 'important') _buildBadge('ضروري', Icons.warning, Colors.orange),
                                        ],
                                      ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4.0),
                                    child: Text(
                                      '${nf.format(item.estimatedPrice ?? 0)} دينار', 
                                      style: const TextStyle(color: Colors.white38, fontSize: 13),
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (item.description != null && item.description!.trim().isNotEmpty)
                                        IconButton(
                                          icon: const Icon(Icons.info_outline, color: Colors.amberAccent),
                                          onPressed: () => _showDescriptionDialog(item.name, item.description!),
                                        ),
                                      IconButton(
                                        icon: const Icon(Icons.settings_outlined, color: Colors.white24), 
                                        onPressed: () => _showItemOptions(item),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(onPressed: _showAddItemDialog, child: const Icon(Icons.add)),
    );
  }

  Widget _buildTotalsHeader(double remaining, double spent) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: const Color(0xFF2C5364).withOpacity(0.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryCard('المتبقي', remaining, Colors.orange),
          _buildSummaryCard('المصروف', spent, const Color(0xFF92FE9D)),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(String title, double amount, Color color) {
    return Column(
      children: [
        Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        Text('${nf.format(amount)} دينار', style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
