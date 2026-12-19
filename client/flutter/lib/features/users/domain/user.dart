class SakhaUser {
 const SakhaUser({required this.id,required this.username,required this.displayName});
 final int id;final String username,displayName;
 factory SakhaUser.fromJson(Map<String,dynamic> j)=>SakhaUser(id:j['id'] as int,username:j['username'] as String,displayName:(j['displayName']??j['display_name']??j['username']) as String);
}
