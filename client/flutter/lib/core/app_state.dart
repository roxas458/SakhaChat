import 'package:flutter/foundation.dart';
import 'event_bus.dart';
class AppState extends ChangeNotifier {
 AppState(this.events);
 final AppEventBus events;
 bool connected=false;String? lastError;
 void setConnected(bool value){if(connected==value)return;connected=value;events.emit(ConnectionStateEvent(value));notifyListeners();}
 void setError(String? value){lastError=value;notifyListeners();}
}
