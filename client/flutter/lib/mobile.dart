import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart' as digest;
import 'package:cryptography/cryptography.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'api.dart';
import 'device_identity.dart';
import 'contact_trust.dart';
import 'package:qr_flutter/qr_flutter.dart';

String loc(bool sah,String ru,String sa)=>sah?sa:ru;
String imageData(Uint8List bytes,int size){
  final source=img.decodeImage(bytes);if(source==null)throw FormatException('Unsupported image');
  final resized=img.copyResize(source,width:source.width>=source.height?size:null,height:source.height>source.width?size:null);
  for(var quality=85;quality>=25;quality-=15){
    final encoded='data:image/jpeg;base64,${base64Encode(img.encodeJpg(resized,quality:quality))}';
    if(encoded.length<=(size<=128?70000:250000))return encoded;
  }
  throw FormatException('Image too large');
}
String compressPhoto(Uint8List bytes)=>imageData(bytes,720);
String compressAvatar(Uint8List bytes)=>imageData(bytes,128);
Future<String?> pickPhoto({bool avatar=false})async{
  final x=await ImagePicker().pickImage(source:ImageSource.gallery,maxWidth:1600,maxHeight:1600,imageQuality:90);
  if(x==null)return null;if(await x.length()>12*1024*1024)throw FormatException('Image too large');
  return compute(avatar?compressAvatar:compressPhoto,await x.readAsBytes());
}
Widget photoPreview(String data){
  try{return ClipRRect(borderRadius:BorderRadius.circular(12),child:Image.memory(base64Decode(data.split(',').last),width:220,fit:BoxFit.contain,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)));}
  catch(_){return const Icon(Icons.broken_image);}
}
class ChatMedia{
  final recorder=AudioRecorder();bool recording=false;DateTime? started;String? path;Timer? cutoff;
  Future<Json?> photo()async{final data=await pickPhoto();return data==null?null:{'photo':data};}
  Future<Json?> recordOrStop()async{
    if(!recording){
      if(!await recorder.hasPermission())throw StateError('Microphone permission denied');
      final dir=await getTemporaryDirectory();path='${dir.path}/sakha-${DateTime.now().microsecondsSinceEpoch}.m4a';
      await recorder.start(const RecordConfig(encoder:AudioEncoder.aacLc,bitRate:48000,sampleRate:22050,numChannels:1),path:path!);
      started=DateTime.now();recording=true;
      cutoff=Timer(const Duration(seconds:55),(){unawaited(recorder.pause().catchError((Object _){}));});
      return null;
    }
    cutoff?.cancel();recording=false;final file=await recorder.stop();final duration=DateTime.now().difference(started!).inSeconds.clamp(1,55).toInt();
    if(file==null)return null;
    final f=File(file);
    try{if(await f.length()>510000)throw StateError('Voice message too large');
      return {'voice':'data:audio/mp4;base64,${base64Encode(await f.readAsBytes())}','voiceDuration':duration};
    }finally{if(await f.exists())await f.delete();path=null;}
  }
  Future<void> dispose()async{cutoff?.cancel();try{await recorder.dispose();}finally{if(path!=null){final f=File(path!);if(await f.exists())await f.delete();}}}
}
class VoiceTile extends StatefulWidget{
  const VoiceTile({super.key,required this.data,required this.seconds});
  final String data;final int seconds;
  @override State<VoiceTile> createState()=>_VoiceTileState();
}
class _VoiceTileState extends State<VoiceTile>{
  final player=AudioPlayer();bool playing=false;StreamSubscription<void>? complete;
  @override void initState(){super.initState();complete=player.onPlayerComplete.listen((_){if(mounted)setState(()=>playing=false);});}
  @override void dispose(){complete?.cancel();player.dispose();super.dispose();}
  Future<void> toggle()async{try{if(playing){await player.stop();}else{final data=widget.data;final type=data.split(';').first.replaceFirst('data:','');await player.play(BytesSource(base64Decode(data.split(',').last),mimeType:type));}if(mounted)setState(()=>playing=!playing);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  @override Widget build(BuildContext context)=>Row(mainAxisSize:MainAxisSize.min,children:[IconButton(onPressed:toggle,icon:Icon(playing?Icons.stop:Icons.play_arrow)),Text('${widget.seconds}s')]);
}
// Opt-in encrypted text cache, with a platform-secure key.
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
class ProfilePage extends StatefulWidget{
  const ProfilePage({super.key,required this.api,required this.sah,required this.theme,required this.palette});
  final Api api;final bool sah;final VoidCallback theme,palette;
  @override State<ProfilePage> createState()=>_ProfilePageState();
}
class _ProfilePageState extends State<ProfilePage>{
  final name=TextEditingController(),bio=TextEditingController(),status=TextEditingController(),old=TextEditingController(),password=TextEditingController();
  String? avatar,error;bool ready=false,busy=false,cache=false;
  String t(String a,String b)=>loc(widget.sah,a,b);
  @override void initState(){super.initState();load();}
  Future<void> load()async{try{final p=await widget.api.call('/api/me') as Json;final c=await LocalHistory.enabled();if(!mounted)return;name.text=p['displayName'] as String;bio.text=p['bio'] as String;status.text=p['status'] as String;setState((){avatar=p['avatar'] as String;ready=true;cache=c;});}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<void> save()async{if(busy)return;setState(()=>busy=true);try{await widget.api.call('/api/profile',method:'POST',body:{'displayName':name.text,'bio':bio.text,'status':status.text,'avatar':avatar??'',if(password.text.isNotEmpty)'currentPassword':old.text,if(password.text.isNotEmpty)'newPassword':password.text});old.clear();password.clear();if(mounted)Navigator.pop(context);}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
  @override void dispose(){for(final c in [name,bio,status,old,password]){c.dispose();}super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('Профиль и настройки','Профиль уонна туруоруулар'))),body:ListView(padding:const EdgeInsets.all(20),children:[
    if(error!=null)Text(error!),if(!ready)const LinearProgressIndicator(),
    if(ready)...[
      if((avatar??'').isNotEmpty)Center(child:photoPreview(avatar!)),
      Wrap(children:[TextButton(onPressed:busy?null:()async{try{final x=await pickPhoto(avatar:true);if(x!=null&&mounted)setState(()=>avatar=x);}catch(e){if(mounted)setState(()=>error=e.toString());}},child:Text(t('Выбрать аватар','Хаартыска тал'))),TextButton(onPressed:()=>setState(()=>avatar=''),child:Text(t('Удалить','Сот')))]),
      TextField(controller:name,maxLength:40,decoration:InputDecoration(labelText:t('Имя','Аат'))),
      TextField(controller:bio,maxLength:150,decoration:InputDecoration(labelText:t('О себе','Бэйэҥ тускунан'))),
      TextField(controller:status,maxLength:30,decoration:InputDecoration(labelText:t('Статус','Статус'))),
      TextField(controller:old,obscureText:true,decoration:InputDecoration(labelText:t('Текущий пароль','Билиҥҥи кистэл'))),
      TextField(controller:password,obscureText:true,decoration:InputDecoration(labelText:t('Новый пароль','Саҥа кистэл'))),
      FilledButton(onPressed:busy?null:save,child:Text(t('Сохранить','Бигэргэт'))),
      ListTile(leading:const Icon(Icons.security),title:Text(t('Конфиденциальность и безопасность','Кистэл уонна көмүскэл')),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PrivacyPage(api:widget.api,sah:widget.sah)))),
      ListTile(leading:const Icon(Icons.dark_mode_outlined),title:Text(t('Светлая / тёмная тема','Сырдык / хараҥа тиэмэ')),onTap:widget.theme),
      ListTile(leading:const Icon(Icons.palette_outlined),title:Text(t('Цветовая схема','Өҥө')),subtitle:Text(t('Изменить цвет приложения','Аппликация өҥүн уларыт')),onTap:widget.palette),
      SwitchListTile(title:Text(t('Локальный кэш текста (24 ч)','Суруктары тутуу (24 с.)')),subtitle:Text(t('Шифруется на устройстве; без медиа','Тэрилгэ шифрданар')),value:cache,onChanged:(v)async{try{await LocalHistory.setEnabled(v);if(mounted)setState(()=>cache=v);}catch(e){if(mounted)setState(()=>error=e.toString());}}),
    ]
  ]));
}
class DevicePage extends StatefulWidget {
 const DevicePage({super.key,required this.api,required this.sah,required this.userId});
 final Api api;final bool sah;final int userId;
 @override State<DevicePage> createState()=>_DevicePageState();
}
class _DevicePageState extends State<DevicePage>{
 List<Json> devices=[];String? error;bool busy=false;String? localId;int? account;String? contactFingerprint;TrustStatus? trust;
 String t(String ru,String sa)=>loc(widget.sah,ru,sa);
 @override void initState(){super.initState();load();}
 Future<void> load()async{
 if(busy)return;setState(()=>busy=true);
 try{final me=await widget.api.call('/api/me') as Json;if(me['id']==widget.userId){try{localId=(await DeviceIdentity.register(widget.api,widget.userId))['id'] as String;}catch(e){error=e.toString();}}
 final rows=(await widget.api.call('/api/devices/${widget.userId}') as List).cast<Json>();
 final confirmed=rows.where((x)=>x['confirmed_at']!=null).toList();final fp=confirmed.isEmpty?null:ContactTrust.fingerprint(confirmed);final owner=me['id'] as int;final state=fp==null?null:await ContactTrust.status(widget.api.origin,owner,widget.userId,fp);
 if(mounted)setState((){devices=rows;account=owner;contactFingerprint=fp;trust=state;});
 }catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 String fingerprint(Json row)=>digest.sha256.convert([...base64Decode(row['signing_key'] as String),...base64Decode(row['exchange_key'] as String)]).toString();
 Future<void> confirm(Json row)async{
 final controller=TextEditingController();final password=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Подтвердить устройство паролем','Тэрил кистэлинэн бигэргэт')),content:TextField(controller:controller,obscureText:true),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,controller.text),child:Text(t('Подтвердить','Бигэргэт')))]));controller.dispose();if(password==null)return;
 try{await widget.api.call('/api/devices/${row['id']}/confirm',method:'POST',body:{'password':password});await load();}catch(e){if(mounted)setState(()=>error=e.toString());}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('Ключи устройств','Тэрил күлүүстэрэ')),actions:[IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(16),children:[
 if(busy)const LinearProgressIndicator(),if(error!=null)Text(error!),
 Text(t('Сравните отпечаток по независимому каналу. Это ещё не сквозное шифрование.','Күлүүс бэлиэтин тэҥнээ. Бу өссө E2EE буолбат.')),
 if(account!=null&&account!=widget.userId)...[
 if(trust==TrustStatus.changed)Text(t('Внимание: набор ключей изменился. Проверьте собеседника повторно.','Сэрэх: күлүүстэр уларыйбыт. Хатылаан бэрэбиэркэлээ.'),style:TextStyle(color:Theme.of(context).colorScheme.error)),
 if(contactFingerprint!=null)SelectableText(contactFingerprint!),
 if(trust==TrustStatus.verified)Text(t('Отпечаток совпадает с сохранённым','Күлүүс бэлиэтэ сөп түбэһэр')),
 if(contactFingerprint!=null&&trust!=TrustStatus.verified)OutlinedButton(onPressed:busy?null:()async{
 final fp=contactFingerprint!,owner=account!;
 final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Вы сравнили весь отпечаток с собеседником по независимому каналу?','Күлүүс бэлиэтин тэҥнээтиҥ дуо?')),content:SelectableText(fp),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('Совпадает','Сөп түбэһэр')))]));
 if(ok!=true||!mounted)return;try{await ContactTrust.confirm(widget.api.origin,owner,widget.userId,fp);await load();}catch(e){if(mounted)setState(()=>error=e.toString());}
 },child:Text(t('Подтвердить отпечаток','Күлүүс бэлиэтин бигэргэт'))),
 ],
 for(final row in devices)Card(child:ListTile(title:Text(row['id']==localId?t('Это устройство','Бу тэрил'):t('Устройство','Тэрил')),subtitle:Text('${row['confirmed_at']==null?t('Не подтверждено','Бигэргэтиллибэтэх'):t('Подтверждено паролем','Кистэлэн бигэргэтиллибит')}\n${fingerprint(row)}'),onTap:()=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Отпечаток ключа','Күлүүс бэлиэтэ')),content:SizedBox(width:240,child:Column(mainAxisSize:MainAxisSize.min,children:[QrImageView(data:'sakhachat-key-v1:${fingerprint(row)}',backgroundColor:Colors.white,size:200),SelectableText(fingerprint(row))])))),trailing:row['id']==localId&&row['confirmed_at']==null?TextButton(onPressed:()=>confirm(row),child:Text(t('Подтвердить','Бигэргэт'))):null)),
 ]));
}

class PrivacyPage extends StatefulWidget {
 const PrivacyPage({super.key,required this.api,required this.sah});
 final Api api;final bool sah;
 @override State<PrivacyPage> createState()=>_PrivacyPageState();
}
class _PrivacyPageState extends State<PrivacyPage>{
 Json? settings;List<Json> sessions=[],blocks=[];bool busy=false,cache=false;String? error;
 String t(String ru,String sa)=>loc(widget.sah,ru,sa);
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  if(mounted)setState(()=>busy=true);
  try{final r=await Future.wait([widget.api.call('/api/privacy'),widget.api.call('/api/sessions'),widget.api.call('/api/blocks'),LocalHistory.enabled()]);
   if(mounted)setState((){settings=r[0] as Json;sessions=(r[1] as List).cast<Json>();blocks=(r[2] as List).cast<Json>();cache=r[3] as bool;error=null;});
  }catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> change(String key,bool value)async{
  if(busy||settings==null)return;setState(()=>busy=true);
  try{final next={...settings!,key:value};await widget.api.call('/api/privacy',method:'PUT',body:next);if(mounted)setState(()=>settings=next);}
  catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> remove(String path)async{
  if(busy)return;
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Подтвердить действие','Дьайыыны бигэргэт')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('Подтвердить','Бигэргэт')))]));
  if(ok!=true||!mounted)return;setState(()=>busy=true);
  try{await widget.api.call(path,method:'DELETE');await load();}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('Конфиденциальность и безопасность','Кистэл уонна көмүскэл')),actions:[IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(16),children:[
 if(busy)const LinearProgressIndicator(),if(error!=null)Text(error!),
 if(settings!=null)...[
 SwitchListTile(title:Text(t('Показывать информацию профиля','Профиль туһунан көрдөр')),value:settings!['profile_visible']==true,onChanged:busy?null:(v)=>change('profile_visible',v)),
 SwitchListTile(title:Text(t('Показывать сетевой статус','Ситимҥэ бааргын көрдөр')),value:settings!['presence_visible']==true,onChanged:busy?null:(v)=>change('presence_visible',v)),
 SwitchListTile(title:Text(t('Сообщения от незнакомых','Билбэт дьонтон сурук')),value:settings!['allow_new_messages']==true,onChanged:busy?null:(v)=>change('allow_new_messages',v)),
 ],
 SwitchListTile(title:Text(t('Зашифрованная локальная история','Шифрдаммыт суруктар')),value:cache,onChanged:busy?null:(v)async{try{await LocalHistory.setEnabled(v);if(mounted)setState(()=>cache=v);}catch(e){if(mounted)setState(()=>error=e.toString());}}),
 ListTile(leading:const Icon(Icons.key),title:Text(t('Ключи устройств','Тэрил күлүүстэрэ')),onTap:()async{try{final me=await widget.api.call('/api/me') as Json;if(mounted)await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DevicePage(api:widget.api,sah:widget.sah,userId:me['id'] as int)));}catch(e){if(mounted)setState(()=>error=e.toString());}}),
 const Divider(),Text(t('Активные сессии','Үлэлиир сессиялар'),style:Theme.of(context).textTheme.titleMedium),
 for(final session in sessions)ListTile(leading:const Icon(Icons.devices),title:Text(session['current']==true?t('Текущая сессия','Билиҥҥи сессия'):t('Другая сессия','Атын сессия')),subtitle:Text('${session['createdAt']}'),trailing:session['current']==true?null:IconButton(onPressed:busy?null:()=>remove('/api/sessions/${session['id']}'),icon:const Icon(Icons.logout))),
 const Divider(),Text(t('Заблокированные пользователи','Блоктаммыт дьон'),style:Theme.of(context).textTheme.titleMedium),
 for(final block in blocks)ListTile(title:Text('${block['display_name']??block['target_id']}'),subtitle:Text('${block['username']??''}'),trailing:TextButton(onPressed:busy?null:()=>remove('/api/blocks/${block['target_id']}'),child:Text(t('Разблокировать','Блоктан таһаар')))),
 ]));
}

class GroupPage extends StatefulWidget{
  const GroupPage({super.key,required this.api,required this.userId,required this.sah,this.groupId});
  final Api api;final int userId;final bool sah;final int? groupId;
  @override State<GroupPage> createState()=>_GroupPageState();
}
class _GroupPageState extends State<GroupPage>{
  final name=TextEditingController(),search=TextEditingController();final selected=<int,Json>{};List<Json> found=[],members=[];int? creator;String? error;bool busy=false;
  String t(String a,String b)=>loc(widget.sah,a,b);
  String get path=>'/api/groups/${widget.groupId}';
  @override void initState(){super.initState();if(widget.groupId!=null)load();}
  Future<void> load()async{try{final g=await widget.api.call(path) as Json;if(mounted)setState((){creator=g['creatorId'] as int;members=(g['members'] as List).cast<Json>();name.text=g['name'] as String;});}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<void> run(Future<dynamic> Function() fn,{bool close=false})async{if(busy)return;setState(()=>busy=true);try{await fn();if(!mounted)return;if(close){Navigator.pop(context);}else{await load();}}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
  Future<void> find()async{try{final r=await widget.api.chats(search.text.trim());if(mounted)setState(()=>found=r.where((x)=>x['kind']=='direct'&&x['id']!=widget.userId&&!members.any((m)=>m['id']==x['id'])).toList());}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<bool> confirm()async=>await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Подтвердить действие?','Бигэргэтэҕин дуо?')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('OK'))]))==true;
  @override void dispose(){name.dispose();search.dispose();super.dispose();}
  @override Widget build(BuildContext context){final create=widget.groupId==null,owner=creator==widget.userId;return Scaffold(appBar:AppBar(title:Text(create?t('Новая группа','Саҥа бөлөх'):name.text)),body:ListView(padding:const EdgeInsets.all(16),children:[
    if(error!=null)Text(error!),if(busy)const LinearProgressIndicator(),
    TextField(controller:name,readOnly:!create&&!owner,maxLength:40,decoration:InputDecoration(labelText:t('Название','Аата'))),
    if(!create&&owner)TextButton(onPressed:busy?null:()=>run(()=>widget.api.call(path,method:'PATCH',body:{'name':name.text})),child:Text(t('Переименовать','Аатын уларыт'))),
    if(create||owner)...[
      TextField(controller:search,decoration:InputDecoration(labelText:t('Логин участника','Кыттааччы аата'),suffixIcon:IconButton(onPressed:()=>find(),icon:const Icon(Icons.search))),onSubmitted:(_)=>find()),
      for(final u in found)ListTile(title:Text('${u['title']}'),trailing:create?Checkbox(value:selected.containsKey(u['id']),onChanged:(v)=>setState((){if(v==true){selected[u['id'] as int]=u;}else{selected.remove(u['id']);}})):IconButton(onPressed:busy?null:()=>run(()=>widget.api.call('$path/members',method:'POST',body:{'userId':u['id']})),icon:const Icon(Icons.person_add))),
    ],
    if(create)...[for(final u in selected.values)Chip(label:Text('${u['title']}'),onDeleted:()=>setState(()=>selected.remove(u['id']))),FilledButton(onPressed:busy||selected.isEmpty?null:()=>run(()=>widget.api.call('/api/groups',method:'POST',body:{'name':name.text,'memberIds':selected.keys.toList()}),close:true),child:Text(t('Создать группу','Бөлөх оҥор')))]
    else...[
      for(final m in members)ListTile(title:Text('${m['displayName']}'),subtitle:Text('@${m['username']}'),trailing:owner&&m['id']!=creator?IconButton(icon:const Icon(Icons.person_remove),onPressed:()async{if(await confirm())run(()=>widget.api.call('$path/members/${m['id']}',method:'DELETE'));}):null),
      if(creator!=null)TextButton(onPressed:busy?null:()async{if(await confirm())run(()=>widget.api.call(owner?path:'$path/members/${widget.userId}',method:'DELETE'),close:true);},child:Text(owner?t('Удалить группу','Бөлөҕү сот'):t('Покинуть группу','Бөлөхтөн тахыс')))
    ]
  ]));}
}
