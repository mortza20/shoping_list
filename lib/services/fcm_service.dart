import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'service_account.dart';

class FCMService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static String? _currentToken;



  static Future<void> init() async {
    print("FCM: Starting initialization...");
    try {
      NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        // محاولة الحصول على التوكن حتى 3 مرات في حال كان فارغاً
        for (int i = 0; i < 3; i++) {
          _currentToken = await _messaging.getToken();
          if (_currentToken != null) break;
          print("FCM: Token is null, retrying in 2 seconds... (Attempt ${i + 1})");
          await Future.delayed(const Duration(seconds: 2));
        }

        if (_currentToken != null) {
          print("FCM: Token obtained: $_currentToken");
        } else {
          print("FCM: Failed to obtain token after 3 attempts");
        }
        
        _messaging.onTokenRefresh.listen((newToken) {
          _currentToken = newToken;
          print("FCM: Token refreshed: $_currentToken");
        });

        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          print("FCM: Foreground message received: ${message.notification?.title}");
        });
      } else {
        print("FCM: User declined or has not accepted permission");
      }
    } catch (e) {
      print("FCM INIT ERROR: $e");
    }
  }

  static Future<void> subscribeToList(String listId) async {
    if (_currentToken == null) {
      print("FCM: Cannot subscribe to $listId, token is null");
      return;
    }
    
    print("FCM: Subscribing to list: $listId");
    await FirebaseFirestore.instance.collection('lists').doc(listId).set({
      'tokens': FieldValue.arrayUnion([_currentToken])
    }, SetOptions(merge: true));
  }

  static Future<void> unsubscribeFromList(String listId) async {
    if (_currentToken == null) return;
    
    print("FCM: Unsubscribing from list: $listId");
    await FirebaseFirestore.instance.collection('lists').doc(listId).update({
      'tokens': FieldValue.arrayRemove([_currentToken])
    }).catchError((e) => null);
  }

  static Future<void> sendNotificationToList(String listId, String title, String body, {String? itemId}) async {
    print("FCM: Attempting to send notification to list: $listId");
    try {
      final doc = await FirebaseFirestore.instance.collection('lists').doc(listId).get();
      if (!doc.exists) {
        print("FCM: List $listId does not exist");
        return;
      }

      final data = doc.data() as Map<String, dynamic>;
      final List<dynamic> tokens = data['tokens'] ?? [];
      
      final targetTokens = tokens.where((t) => t != _currentToken).toList();
      print("FCM: Found ${tokens.length} total tokens, ${targetTokens.length} target tokens");
      
      if (targetTokens.isEmpty) {
        print("FCM: No target tokens to send to");
        return;
      }

      final accountCredentials = ServiceAccountCredentials.fromJson(serviceAccountCredentials);
      final scopes = ['https://www.googleapis.com/auth/firebase.messaging'];
      final client = await clientViaServiceAccount(accountCredentials, scopes);

      final projectId = serviceAccountCredentials['project_id'];
      final url = Uri.parse('https://fcm.googleapis.com/v1/projects/$projectId/messages:send');

      for (var token in targetTokens) {
        final payload = {
          'message': {
            'token': token,
            'notification': {
              'title': title,
              'body': body,
            },
            'data': {
              'listId': listId,
              'itemId': itemId ?? '',
              'click_action': 'FLUTTER_NOTIFICATION_CLICK',
            },
            'android': {
              'priority': 'HIGH',
              'notification': {
                'sound': 'default',
              }
            },
            'apns': {
              'payload': {
                'aps': {
                  'content-available': 1,
                  'sound': 'default',
                }
              }
            }
          }
        };

        final response = await client.post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        );
        print("FCM: Notification sent to ${token.substring(0, 10)}..., response: ${response.statusCode}");
        if (response.statusCode != 200) {
          print("FCM Detail: ${response.body}");
        }
      }
      
      client.close();
    } catch (e) {
      print('FCM ERROR: $e');
    }
  }
}
