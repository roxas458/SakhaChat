import 'dart:convert';
import 'package:crypto/crypto.dart' as digest;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum TrustStatus { unknown, verified, changed }

class ContactTrust {
 static const storage=FlutterSecureStorage();
 static String scope(String origin,int account,int peer)=>'trust.v1.${digest.sha256.convert(utf8.encode(jsonEncode([origin,account,peer])))}';
 static String fingerprint(List<Map<String,dynamic>> devices){
  final keys=devices.map((d)=>'${d['signing_key']}:${d['exchange_key']}').toSet().toList()..sort();
  if(keys.isEmpty)throw StateError('No confirmed keys');
  return digest.sha256.convert(utf8.encode(jsonEncode(keys))).toString();
 }
 static Future<TrustStatus> status(String origin,int account,int peer,String fingerprint)async{
  final old=await storage.read(key:scope(origin,account,peer));
  return old==null?TrustStatus.unknown:old==fingerprint?TrustStatus.verified:TrustStatus.changed;
 }
 static Future<void> confirm(String origin,int account,int peer,String fingerprint)async{
  if(!RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint))throw ArgumentError('Invalid fingerprint');
  await storage.write(key:scope(origin,account,peer),value:fingerprint);
 }
}
