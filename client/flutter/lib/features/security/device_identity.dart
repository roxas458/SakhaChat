import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as digest;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../api.dart';

class DeviceIdentity {
 static const storage=FlutterSecureStorage();
 static final Map<String,Future<Json>> _pending={};
 static Future<Json> register(Api api,int userId){final key='${api.origin}|$userId';return _pending.putIfAbsent(key,()=>_register(api,userId).whenComplete(()=>_pending.remove(key)));}
 static Future<Json> _register(Api api,int userId) async {
  final scope='identity.v1.${digest.sha256.convert(utf8.encode('${api.origin}|$userId'))}';
  final saved=await storage.read(key:scope);
  final signing=Ed25519();
  final exchange=X25519();
  final data=saved==null?null:jsonDecode(saved) as Json;
  final signPair=data==null?await signing.newKeyPair():await signing.newKeyPairFromSeed(base64Decode(data['sign'] as String));
  final exchangePair=data==null?await exchange.newKeyPair():await exchange.newKeyPairFromSeed(base64Decode(data['exchange'] as String));
  if(data==null)await storage.write(key:scope,value:jsonEncode({'sign':base64Encode(await signPair.extractPrivateKeyBytes()),'exchange':base64Encode(await exchangePair.extractPrivateKeyBytes())}));
  final signPublic=await signPair.extractPublicKey();
  final exchangePublic=await exchangePair.extractPublicKey();
  final proof=await signing.sign([...utf8.encode('SakhaChat device v1\u0000'),...exchangePublic.bytes],keyPair:signPair);
  return await api.call('/api/devices',method:'POST',body:{'signingKey':base64Encode(signPublic.bytes),'exchangeKey':base64Encode(exchangePublic.bytes),'signature':base64Encode(proof.bytes)}) as Json;
 }
}
