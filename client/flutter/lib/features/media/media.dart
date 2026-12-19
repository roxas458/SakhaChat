part of '../../mobile.dart';

String loc(bool sah,String ru,String sa)=>localize(sah,ru,sa);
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
