import 'package:flutter/services.dart';

/// Contract only: never falls back to plaintext or experimental key exchange.
class NativeProtocol {
 static const channel=MethodChannel('sakhachat/secure_protocol');
 static Future<bool> available()async{
  try{return await channel.invokeMethod<bool>('available')==true;}on MissingPluginException{return false;}on PlatformException{return false;}
 }
 static Future<Uint8List> decrypt(String address,Uint8List ciphertext)async{
  if(!await available())throw StateError('Reviewed native protocol unavailable');
  final result=await channel.invokeMethod<Uint8List>('decrypt',{'address':address,'ciphertext':ciphertext});
  if(result==null)throw StateError('Decryption failed');
  return result;
 }
 static Future<Uint8List> encrypt(String address,Uint8List plaintext)async{
  if(!await available())throw StateError('Reviewed native protocol unavailable');
  final result=await channel.invokeMethod<Uint8List>('encrypt',{'address':address,'plaintext':plaintext});
  if(result==null||result.isEmpty)throw StateError('Encryption failed');
  return result;
 }
}
