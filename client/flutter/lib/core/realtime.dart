import 'package:socket_io_client/socket_io_client.dart' as sio;
import '../api.dart';
class RealtimeRuntime {
 RealtimeRuntime(Api api):socket=sio.io(api.origin,sio.OptionBuilder().setTransports(['websocket']).setAuth({'token':api.token}).disableAutoConnect().enableForceNew().enableReconnection().build());
 final sio.Socket socket;
 void close()=>socket.dispose();
}
