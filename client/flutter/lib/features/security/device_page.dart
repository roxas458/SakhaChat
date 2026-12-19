part of '../../mobile.dart';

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

