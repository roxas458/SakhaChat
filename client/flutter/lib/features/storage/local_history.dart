part of '../../mobile.dart';

class LocalHistory{
  static const storage=FlutterSecureStorage();
  static final algorithm=AesGcm.with256bits();
  static Future<bool> enabled()async=>await storage.read(key:'history.enabled')=='1';
  static String scope(Api api,int uid,Json chat)=>digest.sha256.convert(utf8.encode('${api.origin}|$uid|${chat['kind']}|${chat['id']}')).toString();
  static Future<Directory> directory()async=>Directory('${(await getApplicationSupportDirectory()).path}/history-v1');
  static Future<void> setEnabled(bool value)async{if(!value){await clear();}else{await storage.write(key:'history.enabled',value:'1');}}
  static Future<void> clear()async{await storage.delete(key:'history.enabled');await storage.delete(key:'history.key');final d=await directory();if(await d.exists())await d.delete(recursive:true);}
  static Future<void> remove(Api a,int uid,Json chat)async{try{final f=File('${(await directory()).path}/${scope(a,uid,chat)}');if(await f.exists())await f.delete();}catch(_){}}
  static Future<void> save(Api a,int uid,Json chat,List<Json> messages)async{
    if(!await enabled())return;
    var key=await storage.read(key:'history.key');
    if(key==null){key=base64Encode(await (await algorithm.newSecretKey()).extractBytes());await storage.write(key:'history.key',value:key);}
    final id=scope(a,uid,chat);
    final rows=messages.reversed.take(40).toList().reversed.map((m)=>{...m,'photo':'','voice':'','reply':null,'receipts':[]}).toList();
    final box=await algorithm.encrypt(utf8.encode(jsonEncode({'at':DateTime.now().millisecondsSinceEpoch,'rows':rows})),secretKey:SecretKey(base64Decode(key)),aad:utf8.encode(id));
    if(!await enabled())return;
    final d=await directory();await d.create(recursive:true);
    final f=File('${d.path}/$id');await f.writeAsBytes(box.concatenation(),flush:true);
    final files=await d.list().where((x)=>x is File).cast<File>().toList();
    final dated=await Future.wait(files.map((f)async=>(f,await f.lastModified())));dated.sort((a,b)=>b.$2.compareTo(a.$2));
    for(final x in dated.skip(30)){await x.$1.delete();}
  }
  static Future<List<Json>> read(Api a,int uid,Json chat)async{
    if(!await enabled())return [];
    final key=await storage.read(key:'history.key');if(key==null)return [];
    final id=scope(a,uid,chat);final f=File('${(await directory()).path}/$id');if(!await f.exists())return [];
    final bytes=await algorithm.decrypt(SecretBox.fromConcatenation(await f.readAsBytes(),nonceLength:12,macLength:16),secretKey:SecretKey(base64Decode(key)),aad:utf8.encode(id));
    final data=jsonDecode(utf8.decode(bytes)) as Json;
    if(DateTime.now().millisecondsSinceEpoch-(data['at'] as int)>Duration.millisecondsPerDay){await f.delete();return [];}
    return (data['rows'] as List).cast<Json>();
  }
}
