import 'dart:async';
class AppEventBus {
 final _events=StreamController<Object>.broadcast(sync:true);
 Stream<T> on<T>()=>_events.stream.where((e)=>e is T).cast<T>();
 void emit(Object event){if(!_events.isClosed)_events.add(event);}
 Future<void> dispose()=>_events.close();
}
class MessageSyncEvent {const MessageSyncEvent(this.kind,this.target);final String kind;final int target;}
class ConnectionStateEvent {const ConnectionStateEvent(this.connected);final bool connected;}
