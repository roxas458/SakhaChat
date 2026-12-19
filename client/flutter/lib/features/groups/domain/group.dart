class SakhaGroup {
 const SakhaGroup({required this.id,required this.name});
 final int id;final String name;
 factory SakhaGroup.fromJson(Map<String,dynamic> j)=>SakhaGroup(id:j['id'] as int,name:j['name'] as String);
}
