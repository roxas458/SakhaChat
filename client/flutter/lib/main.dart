import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mobile.dart';
import 'core/localization.dart';
import 'core/session_runtime.dart';
import 'core/realtime.dart';
import 'device_identity.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import 'api.dart';

part 'features/app/app.dart';
part 'features/auth/login.dart';
part 'features/chats/chat_list.dart';
part 'features/conversation/conversation.dart';
